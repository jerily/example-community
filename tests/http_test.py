"""Exercise a staged installation with isolated data and a real HTTP listener."""
from contextlib import contextmanager
from pathlib import Path
import http.cookiejar
import json
import re
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = Path(__file__).resolve().parents[1]


def install(work):
    subprocess.run(["make", "install", f"PREFIX={work / 'stage'}"], cwd=ROOT, check=True)
    return next((work / "stage/lib").iterdir())


def free_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


@contextmanager
def serve(work, app, port, *args):
    with tempfile.TemporaryFile(mode="w+") as log:
        proc = subprocess.Popen(["tclsh9.1", app / "main.tcl", "--port", str(port), *args],
                                cwd=work, stdout=log, stderr=log)
        try:
            for _ in range(150):
                if proc.poll() is not None:
                    raise RuntimeError("Site exited during startup")
                try:
                    with socket.create_connection(("127.0.0.1", port), timeout=.2):
                        break
                except OSError:
                    time.sleep(.05)
            else:
                raise RuntimeError("Site did not start")
            yield
        except Exception:
            log.seek(0)
            print(log.read())
            raise
        finally:
            proc.terminate()
            proc.wait(timeout=10)


def field(body, name):
    return re.search(rf'name="{name}" value="([^"]+)"', body)[1]


def code(body):
    return re.search(r'id="local-code">([0-9]+)', body)[1]


class Browser:
    def __init__(self, base):
        self.base = base
        self.client = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))

    def request(self, path, status=200, data=None, headers=None):
        request = urllib.request.Request(self.base + path, data=data, headers=headers or {})
        if data is not None:
            request.add_header("Origin", self.base)
        try:
            response = self.client.open(request, timeout=10)
        except urllib.error.HTTPError as error:
            response = error
        with response:
            self.path = urllib.parse.urlsplit(response.url).path
            assert response.status == status, (path, status, response.status, self.path)
            return response.read().decode()

    def post(self, path, form, status=200, **values):
        values.setdefault("csrf", field(form, "csrf"))
        return self.request(path, status, urllib.parse.urlencode(values).encode())

    def upload(self, section, form, file):
        headers = {"X-File-Name": file.name, "X-File-Mime": "image/svg+xml",
                   "X-CSRF-Token": field(form, "csrf"), "Content-Type": "application/octet-stream"}
        return json.loads(self.request(f"/{section}/files/upload", 201, file.read_bytes(), headers))

    def register(self, role):
        self.email = role + "@example.test"
        verify = self.post("/user/register", self.request("/user/register"), email=self.email,
                           password="Seeds for the spring", first_name=role.title(), last_name="Gardener")
        account = self.post("/user/verify", verify, code=code(verify))
        assert self.email in account

    def moderate(self, topic, action):
        path = "/forum/moderate/topics/" + topic.split("/")[-1] + "/" + action
        form = self.request(path)
        self.post(path, form, revision=field(form, "revision"), reason="Reviewed the seed exchange")


def main():
    port = free_port()
    base = f"http://localhost:{port}"
    guest, member, editor, moderator, admin = [Browser(base) for _ in range(5)]
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        app = install(work)
        ini = work / "test.ini"
        ini.write_text("[groups]\nadmin = admin@example.test\neditor = editor@example.test\n"
                       "moderator = mod@example.test\n[mount@forum]\nmoderation = true\n")
        picture = app / "public/yard.svg"
        with serve(work, app, port, "--config", ini):
            assert "A little space to grow" in guest.request("/")
            assert "Juniper Yard" in guest.request("/wiki/first-visit")
            assert "green-gate" in guest.request("/blog")
            assert "Sign in" in guest.request("/forum/new") and guest.path == "/user/login"
            guest.request("/wiki/_edit/home", 403)
            guest.request("/wiki/files/", 401)
            guest.request("/prefs", data=b"key=locale&value=fr-CA")
            assert "Guide pratique" in guest.request("/")
            for browser, role in [(member, "member"), (editor, "editor"), (moderator, "mod"), (admin, "admin")]:
                browser.register(role)
            assert "Manage users" in admin.request("/admin")
            member.request("/admin", 403)
            editor.request("/forum/moderation", 403)
            moderator.request("/wiki/_edit/home", 403)
            member.request("/blog/_new", 403)

            path = "/wiki/_edit/home"
            form = editor.request(path)
            cover = editor.upload("wiki", form, picture)
            guest.request(cover["url"], 404)
            fields = dict(title="Welcome", markdown="# Welcome\n\nBring seeds!",
                          revision=field(form, "revision"), attachment=cover["id"])
            editor.post(path, form, 403, csrf="wrong", **fields)
            editor.post(path, form, **fields)
            editor.post(path, form, 409, **fields)
            assert "Bring seeds!" in guest.request("/")
            assert "<svg" in guest.request(cover["url"])
            guest.request(cover["url"].replace("/wiki/", "/blog/"), 404)
            form = editor.request("/blog/_new")
            photo = editor.upload("blog", form, picture)
            guest.request(photo["url"], 404)
            editor.post("/blog/_new", form, title="New beds", published_at="2027-01-03",
                        markdown="Saturday at ten.", attachment=photo["id"])
            assert "<svg" in guest.request(photo["url"])
            assert "New beds" in guest.request("/")

            form = member.request("/forum/new")
            attachment = member.upload("forum", form, picture)
            guest.request(attachment["url"], 404)
            member.request(attachment["url"].replace("/forum/", "/wiki/"), 404)
            member.post("/forum/new", form, title="Seed exchange", body="**Dill** <script>bad()</script>",
                        attachment=attachment["id"])
            topic = member.path
            assert "Seed exchange" not in guest.request("/")
            assert "Seed exchange" in moderator.request("/forum/moderation")
            moderator.moderate(topic, "approve")
            assert "Seed exchange" in guest.request("/")
            assert "<svg" in guest.request(attachment["url"])
            body = guest.request(topic)
            assert "<strong>Dill</strong>" in body and "<script>bad()" not in body
            assert "Gardener" not in body and member.email not in body
            member.post(topic, member.request(topic), body="Bring envelopes.")
            assert "Bring envelopes" in moderator.request("/forum/moderation?kind=replies")
            moderator.moderate(topic, "hide")
            guest.request(attachment["url"], 404)
            assert "Reviewed the seed exchange" in moderator.request("/forum/moderation/history")

        ini.write_text(ini.read_text().replace("editor@example.test", ""))
        with serve(work, app, port, "--config", ini):
            assert "Bring seeds!" in guest.request("/") and "New beds" in guest.request("/")
            assert "<svg" in guest.request(cover["url"]) and "<svg" in guest.request(photo["url"])
            assert editor.email in editor.request("/user")
            editor.request("/wiki/_edit/home", 403)
            reset = guest.post("/user/forgot", guest.request("/user/forgot"), email=member.email)
            guest.post("/user/reset", reset, code=code(reset), password="A different passphrase")
            member.request("/user")
            assert member.path == "/user/login"
    print("Community passed access, publishing, moderation, attachment and restart checks.")


if __name__ == "__main__":
    main()
