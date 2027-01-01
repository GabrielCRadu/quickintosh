#include "nautilus-view-info.h"
#include "nautilus-files-view.h"
/* Both headers retain the native path widget and its drop targets. */
static GtkWidget *
qi_group (GtkWidget *row, GdkPaintable *scene)
{
    GtkWidget *box = qi_lens (row, scene);
    gtk_widget_add_css_class (box, "qi-capsule");
    return box;
}

static GtkWidget *
qi_button (GtkWidget *box, const char *icon, const char *tip, const char *action)
{
    GtkWidget *button = gtk_button_new ();
    gtk_button_set_child (GTK_BUTTON (button), qi_picture (icon, 18));
    gtk_widget_set_tooltip_text (button, tip);
    gtk_widget_set_focus_on_click (button, FALSE);
    gtk_actionable_set_detailed_action_name (GTK_ACTIONABLE (button), action);
    gtk_box_append (GTK_BOX (box), button);
    return button;
}

/* The bottom bar is a sibling of the toolbar. Keep the current directory
 * bound to the same editor even when the gallery hides the native header. */
static void
qi_edit_location (GSimpleAction *action, GVariant *parameter, NautilusToolbar *self)
{
    nautilus_toolbar_open_location_entry (self, NULL);
}

/* Keep the live Nautilus sort, columns, captions and hidden-file menu.
 * Its second mode switch duplicates the explicit grid/list actions. */
static GtkWidget *
qi_find_widget (GtkWidget *root, GType type)
{
    if (G_TYPE_CHECK_INSTANCE_TYPE (root, type)) return root;
    for (GtkWidget *child = gtk_widget_get_first_child (root); child; child = gtk_widget_get_next_sibling (child)) {
        GtkWidget *match = qi_find_widget (child, type);
        if (match) return match;
    }
    return NULL;
}

static void
qi_view_options (AdwHeaderBar *header, GtkWidget *controls, GtkWidget *views)
{
    if (!controls) return;
    GtkWidget *split = adw_bin_get_child (ADW_BIN (controls));
    GtkWidget *menu = qi_find_widget (split, GTK_TYPE_MENU_BUTTON);
    if (!menu) return;
    for (GtkWidget *child = gtk_widget_get_first_child (split); child; child = gtk_widget_get_next_sibling (child))
        if (GTK_IS_BUTTON (child) || GTK_IS_SEPARATOR (child)) gtk_widget_set_visible (child, FALSE);
    gtk_widget_add_css_class (split, "qi-view-options");
    gtk_menu_button_set_child (GTK_MENU_BUTTON (menu), qi_picture ("dots", 18));
    gtk_widget_set_tooltip_text (menu, _("View Options"));
    g_object_ref (controls);
    if (header)
        adw_header_bar_remove (header, controls);
    else
        gtk_box_remove (GTK_BOX (gtk_widget_get_parent (controls)), controls);
    gtk_box_append (GTK_BOX (views), controls);
    g_object_unref (controls);
}

/* Preserve both named stack pages and their native entry/completion widgets. */
static void
qi_editor_lens (GtkStack *stack, const char *name, GdkPaintable *scene)
{
    GtkWidget *page = gtk_stack_get_child_by_name (stack, name);
    if (!page) return;
    GtkWidget *lens = qi_lens (NULL, scene);
    gtk_widget_add_css_class (lens, "qi-editor");
    g_object_ref (page);
    gtk_stack_remove (stack, page);
    gtk_widget_set_hexpand (page, TRUE);
    gtk_box_append (GTK_BOX (lens), page);
    g_object_unref (page);
    gtk_stack_add_named (stack, lens, name);
}

static void
qi_minimum (GtkWidget *window)
{
    GdkSurface *surface = gtk_native_get_surface (GTK_NATIVE (window));
    GdkMonitor *monitor = gdk_display_get_monitor_at_surface (gtk_widget_get_display (window), surface);
    GdkRectangle bounds = {0, 0, 1060, 700};
    if (monitor) gdk_monitor_get_geometry (monitor, &bounds);
    gtk_widget_set_size_request (window, MIN (980, MAX (1, bounds.width - 40)),
                                 MIN (560, MAX (1, bounds.height - 100)));
}

void qi_toolbar_install (NautilusToolbar *, AdwToolbarView *);
void
qi_toolbar_install (NautilusToolbar *self, AdwToolbarView *content)
{
    GtkWidget *window = GTK_WIDGET (gtk_widget_get_root (GTK_WIDGET (content)));
    AdwBreakpoint *compact = g_object_get_data (G_OBJECT (window), "qi-compact");
    if (!compact)
        g_signal_connect (window, "map", G_CALLBACK (qi_minimum), NULL);
    else {
        AdwOverlaySplitView *split = g_object_get_data (G_OBJECT (window), "qi-split");
        adw_overlay_split_view_set_sidebar_width_fraction (split, 0.26);
        GtkWidget *sidebar = adw_overlay_split_view_get_sidebar (split);
        GtkWidget *find = qi_find_widget (sidebar, GTK_TYPE_TOGGLE_BUTTON);
        if (find) gtk_button_set_child (GTK_BUTTON (find), qi_picture ("search", 18));
        gtk_widget_add_css_class (GTK_WIDGET (content), "content-pane");
    }
    GtkWidget *places = g_object_get_data (G_OBJECT (window), "qi-places");
    GtkWidget *scroller = qi_find_widget (places, GTK_TYPE_SCROLLED_WINDOW);
    if (scroller) qi_track_scroll (GTK_SCROLLED_WINDOW (scroller));
    GtkStack *stack = GTK_STACK (self->toolbar_switcher);
    GtkWidget *path = g_object_ref (self->path_bar);
    gtk_stack_remove (stack, path);
    g_autoptr(GSimpleActionGroup) path_actions = g_simple_action_group_new ();
    g_autoptr(GSimpleAction) edit = g_simple_action_new ("edit-location", NULL);
    g_signal_connect_object (edit, "activate", G_CALLBACK (qi_edit_location), self, 0);
    g_action_map_add_action (G_ACTION_MAP (path_actions), G_ACTION (edit));
    gtk_widget_insert_action_group (path, "toolbar", G_ACTION_GROUP (path_actions));
    /* The native header's managed shortcuts are suspended while it is hidden. */
    GtkShortcutController *shortcuts = GTK_SHORTCUT_CONTROLLER (gtk_shortcut_controller_new ());
    gtk_shortcut_controller_set_scope (shortcuts, GTK_SHORTCUT_SCOPE_MANAGED);
    gtk_shortcut_controller_add_shortcut (shortcuts, gtk_shortcut_new (
        gtk_shortcut_trigger_parse_string ("<control>l|Go|OpenURL"),
        gtk_named_action_new ("toolbar.edit-location")));
    gtk_widget_add_controller (path, GTK_EVENT_CONTROLLER (shortcuts));
    gtk_widget_add_css_class (path, "qi-breadcrumbs");
    adw_toolbar_view_add_bottom_bar (content, path);
    g_object_unref (path);
    GtkWidget *row = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 7);
    gtk_widget_set_halign (row, GTK_ALIGN_END);
    gtk_widget_set_hexpand (GTK_WIDGET (stack), TRUE);
    gtk_widget_set_hexpand (gtk_widget_get_parent (GTK_WIDGET (stack)), TRUE);
    gtk_widget_add_css_class (self->search_button, "qi-search-button");
    gtk_stack_set_hhomogeneous (stack, FALSE);
    gtk_stack_add_named (stack, row, "pathbar");
    toolbar_update_appearance (self);

    GtkWidget *caption = gtk_label_new (NULL);
    gtk_widget_add_css_class (caption, "qi-folder-name");
    gtk_label_set_ellipsize (GTK_LABEL (caption), PANGO_ELLIPSIZE_END);
    gtk_label_set_max_width_chars (GTK_LABEL (caption), 24);
    gtk_widget_set_valign (caption, GTK_ALIGN_CENTER);
    AdwHeaderBar *header = ADW_HEADER_BAR (gtk_widget_get_ancestor (self->history_controls_stack, ADW_TYPE_HEADER_BAR));
    adw_header_bar_pack_start (header, caption);
    g_object_set_data (G_OBJECT (self), "qi-folder-name", caption);

    /* The tab content is a sibling of the header, so the snapshot never
     * includes these lenses. One paintable follows tab and view changes. */
    g_autoptr(GdkPaintable) scene = gtk_widget_paintable_new (adw_toolbar_view_get_content (content));
    qi_editor_lens (stack, "location", scene);
    qi_editor_lens (stack, "search", scene);
    toolbar_update_appearance (self);
    GtkWidget *nav = qi_group (row, scene);
    gtk_widget_add_css_class (nav, "qi-zoom");
    gtk_box_set_spacing (GTK_BOX (nav), 6);
    qi_button (nav, "arrow_upward", _("Go Up"), "slot.up");
    qi_button (nav, "minus", _("Zoom Out"), "view.zoom-out");
    qi_button (nav, "plus", _("Zoom In"), "view.zoom-in");
    GtkWidget *views = qi_group (row, scene);
    GtkWidget *grid = qi_button (views, "grid", _("Grid View"), "view.qi-mode::grid");
    GtkWidget *list = qi_button (views, "list", _("List View"), "view.qi-mode::list");
    g_object_set_data (G_OBJECT (self), "qi-grid", grid);
    g_object_set_data (G_OBJECT (self), "qi-list", list);
    if (!compact) qi_button (views, "image", _("Gallery"), "view.qi-mode::gallery");
    qi_view_options (header, qi_find_widget (GTK_WIDGET (header), NAUTILUS_TYPE_VIEW_CONTROLS), views);
    if (compact) {
        GtkWidget *choices = g_object_get_data (G_OBJECT (window), "qi-choices");
        gtk_menu_button_set_child (GTK_MENU_BUTTON (choices), qi_picture ("filter-2", 18));
        gtk_widget_add_css_class (choices, "qi-capsule");
        GtkWidget *controls = g_object_get_data (G_OBJECT (window), "qi-bottom-views");
        GtkWidget *footer = gtk_widget_get_parent (controls);
        GtkWidget *group = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 0);
        gtk_widget_add_css_class (group, "qi-capsule");
        gtk_widget_set_valign (group, GTK_ALIGN_CENTER);
        gtk_box_append (GTK_BOX (footer), group);
        GtkWidget *bottom_grid = qi_button (group, "grid", _("Grid View"), "view.qi-mode::grid");
        GtkWidget *bottom_list = qi_button (group, "list", _("List View"), "view.qi-mode::list");
        g_object_bind_property (grid, "css-classes", bottom_grid, "css-classes", G_BINDING_SYNC_CREATE);
        g_object_bind_property (list, "css-classes", bottom_list, "css-classes", G_BINDING_SYNC_CREATE);
        qi_view_options (NULL, controls, group);
    }
    /* Keep the native search and path stack together, anchored like Photos. */
    GtkWidget *tools = g_object_ref (adw_header_bar_get_title_widget (header));
    adw_header_bar_set_title_widget (header, gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 0));
    adw_header_bar_pack_end (header, tools);
    g_object_unref (tools);
    if (compact) {
        adw_breakpoint_add_setters (compact, G_OBJECT (nav), "visible", FALSE,
                                    G_OBJECT (views), "visible", FALSE, NULL);
    } else {
        GtkWidget *actions = qi_group (row, scene);
        qi_button (actions, "info", _("Properties"), "view.properties");
        qi_button (actions, "share", _("Share via Email"), "view.send-email");
        qi_button (actions, "star", _("Star"), "view.star");
        qi_button (actions, "visibility", _("Preview"), "view.preview-selection");
    }
    GtkWidget *search = qi_lens (NULL, scene);
    GtkWidget *icon = qi_picture ("search", 18);
    gtk_widget_set_hexpand (icon, TRUE);
    gtk_box_append (GTK_BOX (search), icon);
    gtk_widget_set_size_request (search, 36, 36);
    gtk_button_set_child (GTK_BUTTON (self->search_button), search);
    gtk_button_set_child (GTK_BUTTON (self->sidebar_button), qi_picture ("view_sidebar", 18));
    gtk_widget_add_css_class (self->sidebar_button, "qi-sidebar-toggle");
    if (compact) {
        GObject *split = g_object_get_data (G_OBJECT (window), "qi-split");
        g_object_bind_property (split, "collapsed", self->sidebar_button, "visible", G_BINDING_SYNC_CREATE);
        g_object_bind_property (split, "show-sidebar", self->sidebar_button, "active",
                                G_BINDING_BIDIRECTIONAL | G_BINDING_SYNC_CREATE);
        qi_sync_toolbar (GTK_ROOT (window));
        return;
    }
    g_object_bind_property (g_object_get_data (G_OBJECT (window), "qi-split"), "show-sidebar", self->sidebar_button,
                            "visible", G_BINDING_INVERT_BOOLEAN | G_BINDING_SYNC_CREATE);
}


/* Location entry, search and tab switching must still use the native header. */
void
qi_sync_toolbar (GtkRoot *root)
{
    if (!root) return;
    NautilusToolbar *self = g_object_get_data (G_OBJECT (root), "qi-toolbar");
    if (!self || !self->window_slot) return;
    NautilusFilesView *view = nautilus_window_slot_get_current_view (self->window_slot);
    GtkWidget *grid = g_object_get_data (G_OBJECT (self), "qi-grid");
    GtkWidget *list = g_object_get_data (G_OBJECT (self), "qi-list");
    if (grid && list && view) {
        guint mode = nautilus_files_view_get_view_id (view);
        gtk_widget_remove_css_class (grid, "qi-current");
        gtk_widget_remove_css_class (list, "qi-current");
        if (mode == NAUTILUS_VIEW_GRID_ID) gtk_widget_add_css_class (grid, "qi-current");
        if (mode == NAUTILUS_VIEW_LIST_ID) gtk_widget_add_css_class (list, "qi-current");
    }
    GtkWidget *caption = g_object_get_data (G_OBJECT (self), "qi-folder-name");
    if (caption) {
        gtk_label_set_text (GTK_LABEL (caption), nautilus_window_slot_get_title (self->window_slot));
        gtk_widget_set_visible (caption, !g_strcmp0 (gtk_stack_get_visible_child_name (GTK_STACK (self->toolbar_switcher)), "pathbar"));
    }
    GtkWidget *bar = view ? g_object_get_data (G_OBJECT (view), "qi-bar") : NULL;
    gboolean gallery = bar && !g_strcmp0 (gtk_stack_get_visible_child_name (GTK_STACK (self->toolbar_switcher)), "pathbar");
    /* Photos already places its toolbar over the grid. Its native editors
     * must occupy the same layer, even when the grid is at offset zero. */
    if (bar)
        gtk_widget_remove_css_class (GTK_WIDGET (root), "qi-underlay");
    if (bar && !gallery)
        gtk_widget_add_css_class (GTK_WIDGET (root), "qi-gallery-editor");
    else
        gtk_widget_remove_css_class (GTK_WIDGET (root), "qi-gallery-editor");
    gtk_widget_set_visible (self->search_button_stack,
                            g_strcmp0 (gtk_stack_get_visible_child_name (GTK_STACK (self->toolbar_switcher)), "location") != 0);
    gtk_widget_set_visible (GTK_WIDGET (self), !gallery);
    if (bar) gtk_widget_set_visible (bar, gallery);
}
