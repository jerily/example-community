proc ::community::connection {config} {
    ::web::user::connect [dict create sqlite_path [dict get $config sqlite_path] postgresql [dict get $config postgresql]]
}
# One persistent key bundle, never regenerated over an existing file or in PROD.
proc ::community::keys {config {create 0}} {
    set path [dict get $config key_file]
    if {![file exists $path]} {
        if {!$create || [::web::user::environment] ne "LOCAL"} {error "Provision key_file before starting PROD."}
        file mkdir [file dirname $path]
        set f [open $path {WRONLY CREAT EXCL} 0600]
        try {
            fconfigure $f -encoding utf-8
            puts $f [dict create aead [::tink::aead::create_keyset AES256_GCM] mac [::tink::mac::create_keyset HMAC_SHA256]]
        } finally {close $f}
    }
    set keys [::web::user::read_text $path]
    dict create aead [::tink::register_keyset [dict get $keys aead]] mac [::tink::register_keyset [dict get $keys mac]]
}
proc ::community::initialize {connection config} {
    variable root
    ::tpersist::db_transaction $connection {
        ::web::user::initdb $connection
        ::web::forum::initdb $connection
        ::web::wiki::initdb $connection
        ::web::blog::initdb $connection
        foreach kind {wiki blog} {
            set store [::web::${kind}::create -connection $connection -domain [dict get $config tenant] -title [string totitle $kind]]
            ::web::${kind}::sync $store [file join $root content $kind]
        }
    }
}
proc ::community::router {connection config keys} {
    set router [::tpathexp::router]
    set store [::web::user::create -connection $connection -config [dict merge [dict get $config account] $keys]]
    set properties [site_properties $config]
    set shared [dict create master_template [dict get $config master_template] properties $properties]
    set images [::web::static::wiki::image_store -images-directory [dict get $config images_directory] -images-url-prefix /images]
    set renderer [list ::web::static::wiki::render_content $images]
    set auth [::web::user::mount $router -store $store -config [dict merge $shared [dict get $config user]]]
    set forumConfig [dict merge $shared [dict get $config forum]]
    dict set forumConfig widgets profile [list ::web::user::widget $auth profile]
    dict set forumConfig render_markdown $renderer
    ::web::forum::mount $router -store $store -user $auth -config $forumConfig
    # Content packages receive these properties through their generic callback.
    dict unset shared properties
    foreach kind {wiki blog} {
        set content [::web::${kind}::create -connection $connection -domain [dict get $config tenant] -title [string totitle $kind]]
        if {$kind eq "wiki"} {set homeStore $content}
        ::web::${kind}::mount $router -store $content -prefix /$kind \
            -authorize [list ::web::user::authorize_permission $auth $kind.edit] -csrf [list ::web::user::csrf $auth] \
            -context [list ::community::template_context $config $auth] \
            -render-markdown $renderer \
            -config [dict merge $shared [dict get $config $kind]]
    }
    $router add GET / [list ::community::home $config $homeStore $auth $renderer] -strict true
    $router add GET /images/:path(.*) [list ::web::static::wiki::serve_image $images] -strict true
    $router add GET /site.css ::community::stylesheet -strict true
    $router add GET /yard.svg ::community::illustration -strict true
    return $router
}
# Host-owned properties are evaluated for this request, never saved globally.
proc ::community::site_properties {config} {
    ::web::user::text_fields [dict create site_name [dict get $config site_name] \
        account_prefix [dict get $config user prefix] forum_prefix [dict get $config forum prefix]]
}
proc ::community::template_context {config auth request context} {
    set user [::web::user::current_user $auth $request $context]
    dict merge [site_properties $config] [dict create signed_in [list BOOL [expr {$user ne {}}]]]
}
proc ::community::home {config store auth renderer request context params} {
    variable root
    try {
        set item [::web::wiki::load $store [dict get $config home_path]]
        if {[dict get $item item_type] ne "page"} {::web::wiki::fail 404 "Home must be a wiki page."}
    } trap {WEB WIKI} {message options} {
        return [::web::user::response [lindex [dict get $options -errorcode] 2] $message text/plain]
    }
    set templates [dict create page.html.jinja [dict get $config master_template] home.html.jinja [::web::user::read_text [file join $root templates home.html.jinja]]]
    set fields [::web::user::text_fields [dict create title [dict get $item title] \
        markdown_html [{*}$renderer [dict get $item markdown]] \
        edit_url /wiki/_edit[dict get $item path]]]
    set fields [dict merge $fields [template_context $config $auth $request $context]]
    dict set fields show_edit_controls [list BOOL [::web::user::authorize_permission $auth wiki.edit \
        $request $context edit [dict get $item path]]]
    ::web::user::response 200 [::jinja2::render [dict get $templates home.html.jinja] \
        [::tjson::typed_to_json [list M $fields]] -templates $templates -path home.html.jinja]
}
proc ::community::illustration {request context params} {
    variable root
    ::web::user::response 200 [::web::user::read_text [file join $root assets yard.svg]] image/svg+xml
}
proc ::community::stylesheet {request context params} {
    variable root
    ::web::user::response 200 [::web::user::read_text [file join $root assets site.css]] {text/css; charset=utf-8}
}
proc ::community::dispatch {routes config request context} {
    if {![dict exists $request method]} {dict set request method [dict get $request httpMethod]}
    set expected [lindex [split [dict get $config origin] /] 2]
    if {![string equal -nocase [::web::user::header $request host] $expected]} {
        return [::web::user::response 403 {Use the configured site origin.} text/plain]
    }
    $routes dispatch $request $context
}
