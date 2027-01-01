"""Checked hooks for the pinned Nautilus. Keep its slot, file model and DnD."""
from pathlib import Path
import sys


def replace(unit, old, new):
    path = Path(f'src/nautilus-{unit}.c')
    source = path.read_text()
    if source.count(old) != 1:
        raise ValueError(f'Unexpected {unit} template: {old}')
    path.write_text(source.replace(old, new))


def before(unit, marker, code):
    replace(unit, marker, code + '\n' + marker)


before('window', 'static void\nnautilus_window_init (NautilusWindow *window)',
       'void qi_toolbar_install (NautilusToolbar *, AdwToolbarView *);')
before('window', 'static void\naction_toggle_sidebar (', '#include "sidebar-peek.h"')
before('window', '    revealed = adw_overlay_split_view_get_show_sidebar (ADW_OVERLAY_SPLIT_VIEW (window->split_view));',
       """    /* An explicit click pins a transient preview. */
    QiSidebarPeek *peek = g_object_get_data (G_OBJECT (window->split_view), "qi-sidebar-peek");
    if (peek && peek->preview) {
        qi_peek_reset (peek);
        return;
    }""")
marker = '    gtk_widget_init_template (GTK_WIDGET (window));'
replace('window', marker, marker + '''
    qi_sidebar_peek (ADW_OVERLAY_SPLIT_VIEW (window->split_view));
    qi_toolbar_install (NAUTILUS_TOOLBAR (window->toolbar),
        ADW_TOOLBAR_VIEW (adw_overlay_split_view_get_content (ADW_OVERLAY_SPLIT_VIEW (window->split_view))));''')
replace('window', '''    action = g_action_map_lookup_action (G_ACTION_MAP (window), "toggle-sidebar");
    g_object_bind_property (window->split_view, "collapsed",
                            action, "enabled", G_BINDING_SYNC_CREATE);''',
        '    action = g_action_map_lookup_action (G_ACTION_MAP (window), "toggle-sidebar"); g_simple_action_set_enabled (G_SIMPLE_ACTION (action), TRUE);')
before('pathbar', 'const GActionEntry path_bar_actions[] =', '''static void qi_path_action (GSimpleAction *action, GVariant *state, gpointer owner)
{
    NautilusPathBar *bar = owner;
    if (!bar->context_menu_file) return;
    g_autoptr(GFile) location = nautilus_file_get_location (bar->context_menu_file);
    g_autofree char *path = g_file_get_path (location);
    if (g_str_equal (g_action_get_name (G_ACTION (action)), "copy-path")) {
        g_autofree char *uri = g_file_get_uri (location);
        gdk_clipboard_set_text (gtk_widget_get_clipboard (GTK_WIDGET (bar)), path ? path : uri);
    } else if (path) {
        g_autoptr(GSubprocess) terminal = g_subprocess_new (G_SUBPROCESS_FLAGS_NONE, NULL,
            "kitty", "--directory", path, NULL);
    }
}''')
before('pathbar', '    { .name = "open-item-new-tab",', '''    { .name = "copy-path", .activate = qi_path_action },
    { .name = "terminal", .activate = qi_path_action },''')
before('pathbar', '    self->button_menu_popover = gtk_popover_menu_new_from_model', '''
    g_autoptr(GMenu) paths = g_menu_new ();
    g_menu_append (paths, _("Copy Location"), "pathbar.copy-path");
    g_menu_append (paths, _("Open in Terminal"), "pathbar.terminal");
    g_menu_append_section (self->button_menu, NULL, G_MENU_MODEL (paths));''')
before('pathbar', '    gtk_popover_popup (GTK_POPOVER (self->button_menu_popover));', '''
    g_autoptr(GFile) location = nautilus_file_get_location (self->context_menu_file);
    g_simple_action_set_enabled (G_SIMPLE_ACTION (g_action_map_lookup_action (
        G_ACTION_MAP (self->action_group), "terminal")), g_file_is_native (location));''')
replace('pathbar', '''            if (g_file_equal (button_data->path, self->current_path))
            {
                break;
            }
            else
''', '')
replace('pathbar', 'separator_label = gtk_label_new (G_DIR_SEPARATOR_S);',
        'separator_label = qi_picture ("chevron_right", 12);')
replace('pathbar', 'gtk_image_set_from_gicon (GTK_IMAGE (button_data->image), icon);',
        '''gtk_image_set_from_file (GTK_IMAGE (button_data->image), QI_PNG "/drive.png");
        gtk_image_set_pixel_size (GTK_IMAGE (button_data->image), 15);''')
replace('pathbar', 'child = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 2);',
        'child = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 6);')
before('pathbar', '            gtk_box_append (GTK_BOX (button_data->container), separator_label);',
       '            gtk_box_append (GTK_BOX (child), qi_picture ("folder", 14));')
before('pathbar', '#include "nautilus-pathbar.h"', '#include "qi-picture.h"')
before('toolbar', 'G_DEFINE_TYPE (NautilusToolbar,', '#include "qi-picture.h"')
with open('src/nautilus-toolbar.c', 'a') as stream:
    stream.write('\n#include "qi-toolbar.inc"\n')
before('files-view', 'const GActionEntry view_entries[] =', '#include "qi-gallery.inc"')
before('files-view', '    { .name = "qi-file",', '''    { .name = "qi-mode", .activate = qi_mode, .parameter_type = "s" },
''')
before('files-view', '    /* Prepare empty page for reuse.', '    qi_leave_gallery (self);')
replace('files-view', 'mode == NAUTILUS_MODE_BROWSE &&\n                                 app_info_mailto != NULL);',
        'mode == NAUTILUS_MODE_BROWSE && selection != NULL && app_info_mailto != NULL);')
before('toolbar', '    gtk_widget_class_bind_template_child (widget_class, NautilusToolbar, history_controls_stack);',
       '    gtk_widget_class_bind_template_child_full (widget_class, "show_sidebar_button", FALSE, G_STRUCT_OFFSET (NautilusToolbar, sidebar_button));')
before('grid-view', '    return get_icon_size_for_zoom_level (self->zoom_level);',
       '''    guint size = GPOINTER_TO_UINT (g_object_get_data (G_OBJECT (self), "qi-size"));
    if (size) return size;''')

# All paths to zoom (toolbar, keyboard and the menu) use the same live scale.
before('files-view', 'static void\nupdate_zoom_actions_state (NautilusFilesView *self)',
       '''static void qi_load_dates (NautilusFilesView *);
static void qi_leave_gallery (NautilusFilesView *);
static void qi_loaded (NautilusFilesView *);
static gboolean qi_zoom_action (NautilusFilesView *, int);
static void qi_zoom_state (NautilusFilesView *);''')
before('files-view', '    gint zoom_level = nautilus_list_base_get_zoom_level (self->list_base);\n    GAction *action;',
       '    if (g_object_get_data (G_OBJECT (self), "qi-gallery")) { qi_zoom_state (self); return; }')
for operation, delta in [('zoom_level + 1', 20), ('zoom_level - 1', -20), ('view_info.zoom_level_standard', 0)]:
    before('files-view', f'    nautilus_list_base_set_zoom_level (self->list_base, {operation});',
           f'    if (qi_zoom_action (self, {delta})) return;')
replace('files-view', '    self->in_destruction = TRUE;',
        '    self->in_destruction = TRUE;\n    qi_leave_gallery (self);')
# Real locations retain the native model, including when a tab reuses its view.
before('files-view', '    g_signal_emit (self, signals[END_LOADING], 0, all_files_seen);',
       '    if (all_files_seen) qi_loaded (self);')
before('files-view', '    /* To make search feel fast and smooth as if it were filtering the current',
       """    if (directory != self->directory && g_object_get_data (G_OBJECT (self), "qi-gallery")) {
        qi_leave_gallery (self);
    }""")

# Only gallery cells omit the normal filename and emblem gutters. Keep the
# original item, accessible name, selection, drag controller and thumbnail.
before('grid-cell', 'static void\nnautilus_grid_cell_measure (GtkWidget', '''
static gboolean
qi_media_cell (NautilusGridCell *cell)
{
    NautilusListBase *view = nautilus_view_cell_get_view (NAUTILUS_VIEW_CELL (cell));
    return view && g_object_get_data (G_OBJECT (view), "qi-size");
}''')
before('grid-cell', '    width = EMBLEMS_BOX_WIDTH + icon_size + EMBLEMS_BOX_WIDTH;', '''
    if (qi_media_cell (self)) {
        gtk_widget_measure (self->icon, orientation, -1, &child_min, &child_nat, NULL, NULL);
        *minimum = *natural = orientation == GTK_ORIENTATION_HORIZONTAL
                             ? (int) icon_size : MAX (child_min, (int) icon_size * 2 / 3);
        *min_baseline = *nat_baseline = -1;
        return;
    }''')
before('grid-cell', '    /* Put the icon at the top. Center it horizontally, with', '''
    gboolean gallery = qi_media_cell (self);
    gtk_widget_set_child_visible (self->labels_box, !gallery);
    gtk_widget_set_child_visible (self->emblems_box, !gallery);
    if (gallery) {
        child_allocation = (GtkAllocation) {0, 0, width, height};
        gtk_widget_size_allocate (self->icon, &child_allocation, -1);
        return;
    }''')

before('toolbar', 'static void\ntoolbar_update_appearance (NautilusToolbar *self)',
       'void qi_sync_toolbar (GtkRoot *);')
replace('toolbar', 'search_global ? self->history_controls_placeholder : self->history_controls);',
        '''search_global ? self->history_controls_placeholder : self->history_controls);
    qi_sync_toolbar (gtk_widget_get_root (GTK_WIDGET (self)));''')
before('window','    qi_toolbar_install (NAUTILUS_TOOLBAR (window->toolbar),',
       '''    g_object_set_data (G_OBJECT (window), "qi-toolbar", window->toolbar);
    GtkWidget *places = GTK_WIDGET (window->places_sidebar);
    g_object_set_data (G_OBJECT (window), "qi-split", window->split_view);
    g_object_set_data (G_OBJECT (window), "qi-places", places);''')
before('files-view', '    /* Network view actions */', '    qi_selection_tools (self);')

# Keep the heading current even when a tab changes location without switching view.
before('toolbar', '    gtk_stack_set_visible_child (GTK_STACK (self->history_controls_stack),',
       '''    if (self->window_slot && g_object_get_data (G_OBJECT (self), "qi-folder-name"))
        gtk_label_set_text (g_object_get_data (G_OBJECT (self), "qi-folder-name"),
                            nautilus_window_slot_get_title (self->window_slot));''')
before('search-popover', '    gtk_widget_init_template (GTK_WIDGET (self));',
       '    gtk_widget_add_css_class (GTK_WIDGET (self), "qi-search-filters");')
before('list-base', 'static void\nnautilus_list_base_init (NautilusListBase *self)', '''
static gboolean
qi_end_scroll (gpointer data)
{
    GtkWidget *bar = GTK_WIDGET (data);
    g_object_steal_data (G_OBJECT (bar), "qi-scroll-timeout");
    gtk_widget_remove_css_class (bar, "qi-scrolling");
    gtk_widget_remove_css_class (bar, "qi-scrolled");
    return G_SOURCE_REMOVE;
}

static void
qi_clear_scroll (gpointer data)
{
    g_source_remove (GPOINTER_TO_UINT (data));
}

static void
qi_show_scroll (GtkAdjustment *a, GtkWidget *bar)
{
    if (!gtk_widget_get_mapped (bar)) return;
    gtk_widget_add_css_class (bar, GTK_IS_WINDOW (bar) ? "qi-scrolled" : "qi-scrolling");
    guint timeout = g_timeout_add (780, qi_end_scroll, bar);
    g_object_set_data_full (G_OBJECT (bar), "qi-scroll-timeout", GUINT_TO_POINTER (timeout), qi_clear_scroll);
}

void qi_track_scroll (GtkScrolledWindow *scroll);
void
qi_track_scroll (GtkScrolledWindow *scroll)
{
    GtkWidget *bar = gtk_scrolled_window_get_vscrollbar (scroll);
    if (gtk_widget_has_css_class (bar, "qi-scrollbar")) return;
    gtk_scrolled_window_set_overlay_scrolling (scroll, TRUE);
    gtk_widget_add_css_class (bar, "qi-scrollbar");
    g_signal_connect_object (gtk_scrolled_window_get_vadjustment (scroll), "value-changed",
                             G_CALLBACK (qi_show_scroll), bar, 0);
}

static void
qi_scroll_changed (GtkAdjustment *a, GtkWidget *base)
{
    if (!gtk_widget_get_mapped (base)) return;
    GtkWidget *window = GTK_WIDGET (gtk_widget_get_root (base));
    double distance = gtk_adjustment_get_value (a) - gtk_adjustment_get_lower (a);
    if (distance > .5 &&
        !gtk_widget_has_css_class (base, "qi-photos") &&
        !g_object_get_data (G_OBJECT (gtk_widget_get_display (base)), "qi-solid-gallery") &&
        !adw_style_manager_get_high_contrast (adw_style_manager_get_default ()))
        gtk_widget_add_css_class (window, "qi-underlay");
    else
        gtk_widget_remove_css_class (window, "qi-underlay");
}

static void
qi_history_motion (GtkAdjustment *a, GtkWidget *base)
{
    if (gtk_widget_get_mapped (base))
        qi_show_scroll (a, GTK_WIDGET (gtk_widget_get_root (base)));
}

static void
qi_scroll_mapped (GtkWidget *base, GtkAdjustment *a)
{
    qi_scroll_changed (a, base);
}''')
replace('list-base', '    priv->scrolled_window = gtk_scrolled_window_new ();',
        '''    priv->scrolled_window = gtk_scrolled_window_new ();
    GtkScrolledWindow *scroll = GTK_SCROLLED_WINDOW (priv->scrolled_window);
    gtk_scrolled_window_set_overlay_scrolling (scroll, TRUE);
    GtkAdjustment *vertical = gtk_scrolled_window_get_vadjustment (scroll);
    qi_track_scroll (scroll);
    g_signal_connect_object (vertical, "value-changed", G_CALLBACK (qi_history_motion), self, 0);
    g_signal_connect_object (vertical, "value-changed", G_CALLBACK (qi_scroll_changed), self, 0);
    g_signal_connect_object (self, "map", G_CALLBACK (qi_scroll_mapped), vertical, 0);''')
before('toolbar', '        g_signal_connect_swapped (self->window_slot, "notify::search-visible",',
       '''        g_signal_connect_swapped (self->window_slot, "notify::icon-name",
                                  G_CALLBACK (toolbar_update_appearance), self);''')
before('toolbar', '        g_signal_connect_swapped (self->window_slot, "notify::search-visible",',
       '''        g_signal_connect_swapped (self->window_slot, "notify::title",
                                  G_CALLBACK (toolbar_update_appearance), self);''')

# Install after the chooser has bound its slot and native accept/filter controls.
before('file-chooser', 'static void\nnautilus_file_chooser_constructed (',
       'void qi_toolbar_install (NautilusToolbar *, AdwToolbarView *);')
before('file-chooser', '    gtk_window_set_default_size (GTK_WINDOW (self), width, height);', '''
    /* The window title is still available to the compositor and accessibility. */
    gtk_widget_set_visible (self->title_widget, FALSE);
    g_object_set_data (G_OBJECT (self), "qi-toolbar", self->toolbar);
    g_object_set_data (G_OBJECT (self), "qi-split", self->split_view);
    g_object_set_data (G_OBJECT (self), "qi-places", self->places_sidebar);
    g_object_set_data (G_OBJECT (self), "qi-compact", self->breakpoint);
    qi_toolbar_install (self->toolbar,
        ADW_TOOLBAR_VIEW (adw_overlay_split_view_get_content (ADW_OVERLAY_SPLIT_VIEW (self->split_view))));''')

# The narrow layout owns a second view switcher, independent of the header.
before('file-chooser', '    GtkWidget *choices_menu_button;', '    GtkWidget *view_controls;')
before('file-chooser', '    gtk_widget_class_bind_template_child (widget_class, NautilusFileChooser, choices_menu_button);',
       '    gtk_widget_class_bind_template_child (widget_class, NautilusFileChooser, view_controls);')
before('file-chooser', '    g_object_set_data (G_OBJECT (self), "qi-compact", self->breakpoint);',
       '''    g_object_set_data (G_OBJECT (self), "qi-bottom-views", self->view_controls);
    g_object_set_data (G_OBJECT (self), "qi-choices", self->choices_menu_button);''')

# Keep one sidebar toggle and a window-level F9 shortcut at every width.
chooser_ui = Path('src/resources/ui/nautilus-file-chooser.blp')
blueprint = chooser_ui.read_text()
start = blueprint.index('                    ToggleButton {\n                      active: bind split_view.show-sidebar')
end = blueprint.index('                    Adw.LayoutSlot {', start)
if 'trigger: "F9";' not in blueprint[start:end]:
    raise ValueError('Unexpected chooser sidebar shortcut')
blueprint = blueprint[:start] + blueprint[end:]

# The portal supplies the action label. Give it its own row so it never
# competes with filters, new-folder and the view switcher for 360 px.
accept = """                  [center]
                  Adw.LayoutSlot {
                    id: "accept-button";
                  }

"""
if blueprint.count(accept) != 1:
    raise ValueError('Unexpected narrow chooser actions')
blueprint = blueprint.replace(accept, '')
row = blueprint.index('                CenterBox {', blueprint.index('name: "narrow";'))
blueprint = blueprint[:row] + """                Adw.LayoutSlot {
                  id: "accept-button";
                  halign: center;
                }

""" + blueprint[row:]

def png_control(source, symbolic, png, *, button=False):
    marker = f'icon-name: "{symbolic}-symbolic";'
    if source.count(marker) != 1:
        raise ValueError(f'Unexpected chooser icon: {symbolic}')
    image = f'file: "{sys.argv[1]}/{png}.png"; pixel-size: 18; styles ["qi-picture"]'
    return source.replace(marker, 'child: Image { ' + image + ' };' if button else image)

blueprint = png_control(blueprint, 'folder-new', 'folder-plus', button=True)
blueprint = png_control(blueprint, 'edit-undo', 'arrow-back-up', button=True)
blueprint = png_control(blueprint, 'document-edit', 'pencil')
blueprint = png_control(blueprint, 'funnel-outline', 'filter')

# Keep the toolbar outside the overlay: the sidebar may cover files, never
# the window controls, navigation or search. Preserve the native slot bindings.
start = blueprint.index('          [top]\n          $NautilusToolbar toolbar {')
end = blueprint.index('          content: Adw.Bin slot_container', start)
header = blueprint[start:end]
blueprint = blueprint[:start] + blueprint[end:]
start = blueprint.index('      child: Adw.OverlaySplitView split_view {')
end = blueprint.index('\n    };\n  };\n\n  Adw.Breakpoint', start)
split = blueprint[start:end].replace('child: Adw.OverlaySplitView', 'content: Adw.OverlaySplitView', 1)
start_search = split.index('            [start]\n            ToggleButton {')
end_search = split.index('            title-widget: Label title_widget', start_search)
if 'slot.search-global' not in split[start_search:end_search]:
    raise ValueError('Unexpected chooser sidebar header')
split = split[:start_search] + '            visible: false;\n' + split[end_search:]
chooser_ui.write_text(blueprint[:start] + '      child: Adw.ToolbarView {\n' +
                      header + split + '\n      };' + blueprint[end:])

# Retain Search Everywhere beside the other view actions without changing
# Nautilus' positional sort section or the Ctrl+Shift+F accelerator.
views_ui = chooser_ui.with_name('nautilus-view-controls.blp')
views = views_ui.read_text()
views = png_control(views, 'zoom-out', 'minus', button=True)
views = png_control(views, 'zoom-in', 'plus', button=True)
marker = '    item {\n      label: _("Show _Hidden Files");'
if views.count(marker) != 1:
    raise ValueError('Unexpected view menu')
views_ui.write_text(views.replace(marker, '''    item {
      label: _("Search Everywhere");
      action: "slot.search-global";
    }

''' + marker))
before('file-chooser', 'static void\nnautilus_file_chooser_constructed (', '''
static gboolean
qi_toggle_chooser_sidebar (GtkWidget *widget, GVariant *args, gpointer data)
{
    AdwOverlaySplitView *split = ADW_OVERLAY_SPLIT_VIEW (data);
    adw_overlay_split_view_set_show_sidebar (split, !adw_overlay_split_view_get_show_sidebar (split));
    return TRUE;
}
''')
before('file-chooser', '    gtk_widget_set_visible (self->title_widget, FALSE);', '''
    GtkShortcutController *sidebar_keys = GTK_SHORTCUT_CONTROLLER (gtk_shortcut_controller_new ());
    gtk_shortcut_controller_set_scope (sidebar_keys, GTK_SHORTCUT_SCOPE_MANAGED);
    gtk_shortcut_controller_add_shortcut (sidebar_keys, gtk_shortcut_new (
        gtk_keyval_trigger_new (GDK_KEY_F9, 0),
        gtk_callback_action_new (qi_toggle_chooser_sidebar, self->split_view, NULL)));
    gtk_widget_add_controller (GTK_WIDGET (self), GTK_EVENT_CONTROLLER (sidebar_keys));''')
