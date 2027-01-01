# The host loads these trusted callbacks in the master and each worker.
package require ttrek-web-host 0.3.14
package require ttrek-web-files 0.3.1
package require ttrek-web-forum 2.0.2
package require ttrek-web-wiki 5.1.3
package require ttrek-web-blog 4.1.4
namespace eval ::yard {}

proc ::yard::collection {db kind} {
    set title [dict get {wiki Handbook blog Journal} $kind]
    ::ttrek::web::${kind}::create -connection $db -domain example-community -title $title
}

# Each library precedes its parent in app.json. Non-owner reads use the
# publication rules of that exact collection or discussion.
proc ::yard::mount_options {site provider} {
    set db [dict get $site db]
    set auth [dict get $site auth]
    switch -glob -- $provider {
        ttrek-web-files@* {
            set kind [dict get {wiki_files wiki blog_files blog forum_files forum} [lindex [split $provider @] 1]]
            set files [::ttrek::web::files::create -connection $db -scope yard-$kind \
                -storage-id yard -bucket yard -key-prefix $kind \
                -data-directory [dict get $site config data_directory]]
            if {$kind eq "forum"} {
                set read [list ::ttrek::web::forum::visible_file $auth $files]
            } else {
                set read [list ::ttrek::web::${kind}::published_file [collection $db $kind] $files]
            }
            return [dict create -store $files -read-authorize $read]
        }
        ttrek-web-forum {
            set profile [list ::ttrek::web::user::widget $auth profile]
            return [dict create -files [dict get $site mounts ttrek-web-files@forum_files service] \
                -config [dict create widgets [dict create profile $profile]]]
        }
        ttrek-web-wiki@wiki - ttrek-web-blog@blog {
            set kind [lindex [split $provider @] 1]
            set files [dict get $site mounts ttrek-web-files@${kind}_files service]
            return [dict create -store [collection $db $kind] -files $files \
                -navigation [list [list my_files [dict get $files -prefix]]]]
        }
        default {return {}}
    }
}

# Synchronize once, before the listener starts. Workers only open the stores.
proc ::yard::publish {site initialize} {
    if {$initialize} {
        set root [dict get $site app root]
        foreach kind {wiki blog} {
            set store [dict get $site mounts ttrek-web-$kind@$kind service -store]
            set directory [dict get $site config mount_settings $kind content_dir]
            ::ttrek::web::${kind}::sync $store [file join $root $directory]
        }
    }
    return $site
}
