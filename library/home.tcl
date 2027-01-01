# Navigation and account controls are evaluated for this request on every page.
proc ::app::yard_layout {request params user} {
    asset add yard /style.css
    set locale [prefs get locale]
    if {$locale eq {}} {set locale [lindex [prefs choices locale] 0]}
    set labels {user/menu}
    foreach key {skip forum handbook journal my_files visit tagline} {
        lappend labels [list i18n/maker [dict create page yard label $key locale $locale] yard_$key]
    }
    return [dict create fields [dict create locale [list S $locale] \
        member [list BOOL [dict exists $user id]]] widgets [widget collect {*}$labels]]
}

proc ::app::home {request params user} {
    set sections {
        {wiki_wiki/view_item {path /home} welcome}
        {wiki_wiki/view_item {path /weekly-round} schedule}
        {forum/recent_discussions {limit 4} conversations}
        {blog_blog/recent_posts {limit 3} posts}
    }
    foreach key {join talk recent news hours} {
        lappend sections [list i18n/maker [dict create page yard label $key locale [prefs get locale]] yard_$key]
    }
    return [render home.jinja {title {S Alderwick}} -widgets [widget collect {*}$sections]]
}
