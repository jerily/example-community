#!/usr/bin/env -S ttrek run -- tclsh9.1

set root [file dirname [file normalize [info script]]]
set bootstrap [file join $root site.tcl]
source $bootstrap

set options [::ttrek::web::core::options {--config {} --port {}} {*}$argv]
set app [dict create root $root package example-community title {Juniper Yard} \
    account_home /user layout layout-yard.jinja bootstrap $bootstrap \
    mount_manifest app.json manifest_driven true auto_companions false \
    allowed_packages {ttrek-web-user ttrek-web-forum ttrek-web-wiki ttrek-web-blog
        ttrek-web-files ttrek-web-admin-console ttrek-web-i18n ttrek-web-prefs} \
    permissions {
        admin admin_dashboard.manage,users.manage,groups.permissions.manage,forum.moderate,wiki.edit,blog.edit,i18n.edit
        moderator forum.moderate
        editor wiki.edit,blog.edit
    } providers {mount_options ::yard::mount_options} prepare_site ::yard::publish]

set config [::ttrek::web::host::configuration $app [dict get $options --config]]
if {![dict get $config local] || [dict get $config database dialect] ne "sqlite"} {
    error "Juniper Yard requires loopback HTTP and SQLite."
}
set port [dict get $options --port]
if {$port ne {}} {
    dict set config port $port
    dict set config origin http://localhost:$port
}
::ttrek::web::host::serve_app [dict merge $app $config]
