PREFIX ?= /usr/local
PACKAGE_DIR = $(DESTDIR)$(PREFIX)/lib/example-community1.0.0

.PHONY: install test
install:
	install -d "$(PACKAGE_DIR)"
	install -m 755 main.tcl "$(PACKAGE_DIR)/"
	install -m 644 site.tcl app.json ttrek.json README.md LICENSE "$(PACKAGE_DIR)/"
	cp -R api content etc i18n library public templates "$(PACKAGE_DIR)/"

test:
	ttrek run -- python3 tests/http_test.py
