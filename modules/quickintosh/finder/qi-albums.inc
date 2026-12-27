#include "nautilus-window.h"

#include "qi-album-store.inc"

static void
qi_album_undo (AdwToast *toast, GtkStringObject *item)
{
    guint index = GPOINTER_TO_UINT (g_object_get_data (G_OBJECT (toast), "index"));
    const char *error = qi_album_edit (NULL, item, index);
    AdwToastOverlay *overlay = g_object_get_data (G_OBJECT (toast), "overlay");
    if (error) adw_toast_overlay_add_toast (overlay, adw_toast_new (error));
}

static void
qi_album_notice (GtkWidget *widget, const char *message, GtkStringObject *undo, guint index)
{
    GtkRoot *root = gtk_widget_get_root (widget);
    if (!message || !NAUTILUS_IS_WINDOW (root)) return;
    AdwToastOverlay *overlay = ADW_TOAST_OVERLAY (gtk_widget_get_template_child (
        GTK_WIDGET (root), NAUTILUS_TYPE_WINDOW, "toast_overlay"));
    AdwToast *toast = adw_toast_new (message);
    if (undo) {
        adw_toast_set_priority (toast, ADW_TOAST_PRIORITY_HIGH);
        adw_toast_set_button_label (toast, qi_label ("Undo", "Desfazer", "Deshacer"));
        g_object_set_data (G_OBJECT (toast), "index", GUINT_TO_POINTER (index));
        g_object_set_data (G_OBJECT (toast), "overlay", overlay);
        g_object_set_data_full (G_OBJECT (toast), "item", g_object_ref (undo), g_object_unref);
        g_signal_connect (toast, "button-clicked", G_CALLBACK (qi_album_undo), undo);
    } else {
        adw_toast_set_timeout (toast, 2);
    }
    adw_toast_overlay_add_toast (overlay, toast);
}

static gboolean
qi_album_available (GtkWidget *widget, GFile *file)
{
    g_autofree char *path = g_file_get_path (file);
    if (path && g_file_test (path, G_FILE_TEST_IS_DIR) && g_access (path, R_OK | X_OK) == 0)
        return TRUE;
    qi_album_notice (widget, qi_label ("Folder unavailable", "Pasta indisponível", "Carpeta no disponible"), NULL, 0);
    return FALSE;
}

static void
qi_album_add (GtkWidget *widget, GFile *file)
{
    if (!qi_album_available (widget, file)) return;
    g_autofree char *uri = g_file_get_uri (file);
    g_autofree char *path = g_file_get_path (file);
    if (g_str_equal (path, g_get_home_dir ()) || !g_strcmp0 (path, g_get_user_special_dir (G_USER_DIRECTORY_VIDEOS))) {
        qi_album_notice (widget, qi_label ("Already in sidebar", "Pasta já está na barra lateral", "Ya está en la barra lateral"), NULL, 0);
        return;
    }
    g_autofree char *name = g_filename_display_basename (path);
    g_autoptr(GtkStringObject) item = qi_album_new (uri, name);
    const char *error = qi_album_edit (NULL, item, G_MAXUINT);
    qi_album_notice (widget, error ? error : qi_label ("Added to Albums", "Pasta adicionada a Álbuns", "Carpeta añadida a Álbumes"), NULL, 0);
}

static void
qi_album_selection (GSimpleAction *action, GVariant *parameter, gpointer data)
{
    NautilusFilesView *view = data;
    g_autofree char *path = qi_selected_path (view);
    if (!path || nautilus_window_slot_get_mode (view->slot) != NAUTILUS_MODE_BROWSE) return;
    g_autoptr(GFile) file = g_file_new_for_path (path);
    qi_album_add (GTK_WIDGET (view), file);
}

static void
qi_album_chosen (GObject *source, GAsyncResult *result, gpointer data)
{
    g_autoptr(GtkToggleButton) toggle = data;
    g_autoptr(GError) error = NULL;
    g_autoptr(GFile) file = gtk_file_dialog_select_folder_finish (GTK_FILE_DIALOG (source), result, &error);
    if (!gtk_widget_get_root (GTK_WIDGET (toggle))) return;
    if (file) {
        gtk_toggle_button_set_active (toggle, TRUE);
        qi_album_add (GTK_WIDGET (toggle), file);
    } else if (!g_error_matches (error, GTK_DIALOG_ERROR, GTK_DIALOG_ERROR_DISMISSED))
        qi_album_notice (GTK_WIDGET (toggle), error->message, NULL, 0);
}

static void
qi_album_choose (GtkButton *button, GtkToggleButton *toggle)
{
    g_autoptr(GtkFileDialog) dialog = gtk_file_dialog_new ();
    gtk_file_dialog_set_title (dialog, gtk_widget_get_tooltip_text (GTK_WIDGET (button)));
    gtk_file_dialog_select_folder (dialog, GTK_WINDOW (gtk_widget_get_root (GTK_WIDGET (button))),
                                   NULL, qi_album_chosen, g_object_ref (toggle));
}

static GtkStringObject *
qi_row_album (GtkWidget *row)
{
    return g_object_get_data (G_OBJECT (row), "album");
}

static void
qi_album_action (GSimpleAction *action, GVariant *parameter, gpointer data)
{
    GtkWidget *row = data;
    g_autoptr(GtkStringObject) item = g_object_ref (qi_row_album (row));
    guint index;
    if (!g_list_store_find (qi_albums, item, &index)) return;
    const char *op = g_variant_get_string (parameter, NULL);
    GtkWidget *list = gtk_widget_get_ancestor (row, GTK_TYPE_LIST_BOX);
    GtkStack *stack = g_object_get_data (G_OBJECT (row), "stack");
    NautilusFilesView *view = g_object_get_data (G_OBJECT (list), "owner");
    if (!view || view->in_destruction) return;
    if (g_str_has_prefix (op, "to:")) {
        const char *error = qi_move (item, op + 3, G_MAXUINT);
        if (error) qi_album_notice (list, error, NULL, 0);
        return;
    }
    if (g_str_equal (op, "expand")) {
        gpointer before = g_object_get_data (G_OBJECT (item), "collapsed");
        g_object_set_data (G_OBJECT (item), "collapsed", GINT_TO_POINTER (!before));
        const char *error = qi_album_edit (item, item, index);
        if (error) {
            g_object_set_data (G_OBJECT (item), "collapsed", before);
            qi_album_notice (list, error, NULL, 0);
        }
        return;
    }
    if (g_str_equal (op, "up") || g_str_equal (op, "down")) {
        int step = g_str_equal (op, "up") ? -1 : 1;
        int count = g_list_model_get_n_items (G_LIST_MODEL (qi_albums));
        for (int i = (int) index + step; i >= 0 && i < count; i += step) {
            g_autoptr(GtkStringObject) sibling = g_list_model_get_item (G_LIST_MODEL (qi_albums), i);
            if (!g_str_equal (qi_parent (item), qi_parent (sibling))) continue;
            const char *error = qi_move (item, qi_parent (item), i);
            if (error) qi_album_notice (list, error, NULL, 0);
            break;
        }
        return;
    }
    if (qi_builtin (item) >= 0) {
        if (g_str_equal (op, "open")) qi_open_section (view, qi_builtin (item));
        return;
    }
    if (g_str_equal (op, "rename")) {
        GtkWidget *entry = gtk_stack_get_child_by_name (stack, "edit");
        gtk_editable_set_text (GTK_EDITABLE (entry), gtk_string_object_get_string (item));
        gtk_stack_set_visible_child (stack, entry);
        gtk_widget_grab_focus (entry);
        gtk_editable_select_region (GTK_EDITABLE (entry), 0, -1);
    } else if (g_str_equal (op, "remove")) {
        const char *error = qi_album_edit (item, NULL, index);
        qi_album_notice (list, error ? error : qi_label ("Removed from Sidebar", "Atalho removido da barra lateral", "Acceso eliminado de la barra lateral"),
                         error ? NULL : item, index);
    } else {
        g_autoptr(GFile) file = g_file_new_for_uri (qi_album_uri (item));
        if (!qi_album_available (row, file)) return;
        if (!g_str_equal (op, "tab")) qi_leave_gallery (view);
        NautilusWindow *window = NAUTILUS_WINDOW (gtk_widget_get_root (row));
        g_autoptr(GFile) parent = g_file_get_parent (file);
        if (g_str_equal (op, "reveal") && parent) {
            g_autoptr(NautilusFile) folder = nautilus_file_get (file);
            GList selection = { .data = folder };
            nautilus_window_open_location_full (window, parent, 0, &selection);
        } else {
            nautilus_window_open_location_full (window, file,
                g_str_equal (op, "tab") ? NAUTILUS_OPEN_FLAG_NEW_TAB : 0, NULL);
        }
    }
}

static void
qi_album_rename (GtkEntry *entry, GtkWidget *row)
{
    GtkStringObject *item = qi_row_album (row);
    guint index;
    if (!g_list_store_find (qi_albums, item, &index)) return;
    g_autofree char *name = g_strdup (gtk_editable_get_text (GTK_EDITABLE (entry)));
    g_autoptr(GtkStringObject) renamed = qi_album_new (qi_album_uri (item), g_strstrip (name));
    qi_set_parent (renamed, qi_parent (item));
    g_object_set_data (G_OBJECT (renamed), "collapsed", g_object_get_data (G_OBJECT (item), "collapsed"));
    const char *error = qi_album_edit (item, renamed, index);
    if (error) qi_album_notice (row, error, NULL, 0);
}

static gboolean
qi_album_keypress (GtkEventControllerKey *controller, guint key, guint code, GdkModifierType mods, GtkStack *stack)
{
    if (key != GDK_KEY_Escape) return FALSE;
    gtk_stack_set_visible_child_name (stack, "open");
    gtk_widget_grab_focus (gtk_stack_get_visible_child (stack));
    return TRUE;
}

static const char *
qi_group_name (guint index)
{
    const char *names[] = { qi_label ("Pinned","Fixados","Fijados"),
        qi_label ("Albums","Álbuns","Álbumes"), qi_label ("Other","Outros","Otros") };
    return names[index];
}

static void
qi_destination (GMenu *menu, const char *label, const char *parent)
{
    g_autoptr(GMenuItem) option = g_menu_item_new (label, NULL);
    g_autofree char *op = g_strconcat ("to:", parent, NULL);
    g_menu_item_set_action_and_target (option, "album.run", "s", op);
    g_menu_append_item (menu, option);
}

static void
qi_popup_at (GtkWidget *row, double x, double y)
{
    GtkStringObject *item = qi_row_album (row);
    g_autoptr(GMenu) model = g_menu_new ();
    g_menu_append (model, _("Open"), "album.run::open");
    if (qi_builtin (item) < 0) {
        g_menu_append (model, qi_label ("Open in New Tab", "Abrir em nova aba", "Abrir en otra pestaña"), "album.run::tab");
        g_menu_append (model, qi_label ("Show in Finder", "Mostrar no Finder", "Mostrar en Finder"), "album.run::reveal");
        g_menu_append (model, qi_label ("Rename in Sidebar", "Renomear na barra lateral", "Renombrar en barra lateral"), "album.run::rename");
    }
    GtkWidget *line = gtk_widget_get_parent (row);
    if (gtk_widget_get_prev_sibling (line))
        g_menu_append (model, qi_label ("Move Up","Mover para cima","Subir"), "album.run::up");
    if (gtk_widget_get_next_sibling (line))
        g_menu_append (model, qi_label ("Move Down","Mover para baixo","Bajar"), "album.run::down");
    g_autoptr(GMenu) destinations = g_menu_new ();
    for (guint i = 0; i < 3; i++)
        if (!g_str_equal (qi_parent (item), qi_groups[i]))
            qi_destination (destinations, qi_group_name (i), qi_groups[i]);
    GtkStringObject *parent = qi_lookup (qi_parent (item));
    if (parent) qi_destination (destinations, qi_label ("Move Out", "Retirar da pasta", "Sacar de la carpeta"), qi_parent (parent));
    if (qi_builtin (item) < 0) {
        for (guint i = 0; i < g_list_model_get_n_items (G_LIST_MODEL (qi_albums)); i++) {
            g_autoptr(GtkStringObject) other = g_list_model_get_item (G_LIST_MODEL (qi_albums), i);
            if (qi_can_place (item, qi_album_uri (other)) && other != parent)
                qi_destination (destinations, gtk_string_object_get_string (other), qi_album_uri (other));
        }
    }
    g_menu_append_submenu (model, qi_label ("Move to", "Mover para", "Mover a"), G_MENU_MODEL (destinations));
    if (qi_builtin (item) < 0) {
        g_autoptr(GMenu) remove = g_menu_new ();
        g_menu_append (remove, qi_label ("Remove from Sidebar", "Remover da barra lateral", "Quitar de la barra lateral"), "album.run::remove");
        g_menu_append_section (model, NULL, G_MENU_MODEL (remove));
    }
    GtkWidget *popup = gtk_popover_menu_new_from_model (G_MENU_MODEL (model));
    gtk_widget_set_parent (popup, row);
    gtk_popover_set_pointing_to (GTK_POPOVER (popup), &(GdkRectangle){x,y,1,1});
    g_signal_connect (popup, "closed", G_CALLBACK (gtk_widget_unparent), NULL);
    gtk_popover_popup (GTK_POPOVER (popup));
}

static void
qi_album_popup (GtkGestureClick *gesture, int n, double x, double y, GtkWidget *row)
{
    gtk_gesture_set_state (GTK_GESTURE (gesture), GTK_EVENT_SEQUENCE_CLAIMED);
    qi_popup_at (row, x, y);
}

static gboolean
qi_context_key (GtkEventControllerKey *keys, guint key, guint code, GdkModifierType mods, GtkWidget *row)
{
    if (key != GDK_KEY_Menu && !(key == GDK_KEY_F10 && (mods & GDK_SHIFT_MASK))) return FALSE;
    qi_popup_at (row, 24, 18);
    return TRUE;
}

static GdkContentProvider *
qi_album_drag (GtkDragSource *source, double x, double y, GtkWidget *row)
{
    return gdk_content_provider_new_typed (GTK_TYPE_STRING_OBJECT, qi_row_album (row));
}

static gboolean
qi_hover_expand (gpointer data)
{
    GtkWidget *row = data;
    g_object_steal_data (G_OBJECT (row), "hover-timeout");
    if (!gtk_widget_get_mapped (row)) return G_SOURCE_REMOVE;
    if (qi_row_album (row))
        gtk_widget_activate_action (row, "album.run", "s", "expand");
    else
        gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (gtk_widget_get_first_child (row)), TRUE);
    return G_SOURCE_REMOVE;
}

static void
qi_hover_cancel (gpointer id)
{
    g_source_remove (GPOINTER_TO_UINT (id));
}

static void
qi_drop_leave (GtkDropTarget *target, GtkWidget *row)
{
    g_object_set_data (G_OBJECT (row), "hover-timeout", NULL);
    gtk_widget_remove_css_class (row, "qi-before");
    gtk_widget_remove_css_class (row, "qi-after");
    gtk_widget_remove_css_class (row, "qi-inside");
}

static int
qi_zone (GtkWidget *row, double y, GtkStringObject *source)
{
    GtkStringObject *dest = qi_row_album (row);
    double fraction = y / MAX (1, gtk_widget_get_height (row));
    if (!dest || (source && qi_builtin (source) < 0 && qi_builtin (dest) < 0 &&
                  fraction > .25 && fraction < .75)) return 0;
    return fraction < .5 ? -1 : 1;
}

static GdkDragAction
qi_drag_motion (GtkDropTarget *target, double x, double y, GtkWidget *row)
{
    const GValue *value = gtk_drop_target_get_value (target);
    int zone = qi_zone (row, y, value ? g_value_get_object (value) : NULL);
    if (zone || !gtk_widget_has_css_class (row, "qi-inside")) qi_drop_leave (target, row);
    GtkStringObject *dest = qi_row_album (row);
    if (!zone && !g_object_get_data (G_OBJECT (row), "hover-timeout") &&
        (dest ? g_object_get_data (G_OBJECT (dest), "collapsed") != NULL :
                !gtk_toggle_button_get_active (GTK_TOGGLE_BUTTON (gtk_widget_get_first_child (row))))) {
        guint id = g_timeout_add (650, qi_hover_expand, row);
        g_object_set_data_full (G_OBJECT (row), "hover-timeout", GUINT_TO_POINTER (id), qi_hover_cancel);
    }
    gtk_widget_add_css_class (row, zone < 0 ? "qi-before" : zone > 0 ? "qi-after" : "qi-inside");
    GtkWidget *scroll = gtk_widget_get_ancestor (row, GTK_TYPE_SCROLLED_WINDOW);
    graphene_point_t point;
    if (scroll && gtk_widget_compute_point (row, scroll, &GRAPHENE_POINT_INIT (x,y), &point)) {
        GtkAdjustment *adj = gtk_scrolled_window_get_vadjustment (GTK_SCROLLED_WINDOW (scroll));
        int delta = point.y < 32 ? -12 : point.y > gtk_widget_get_height (scroll) - 32 ? 12 : 0;
        if (delta) gtk_adjustment_set_value (adj, gtk_adjustment_get_value (adj) + delta);
    }
    return GDK_ACTION_MOVE;
}

static gboolean
qi_album_drop (GtkDropTarget *target, const GValue *value, double x, double y, GtkWidget *row)
{
    GtkStringObject *item = g_value_get_object (value);
    GtkStringObject *dest = qi_row_album (row);
    guint from, index = G_MAXUINT;
    if (item == dest || !g_list_store_find (qi_albums, item, &from)) return FALSE;
    int zone = qi_zone (row, y, item);
    const char *parent = g_object_get_data (G_OBJECT (row), "group");
    if (dest) {
        parent = zone ? qi_parent (dest) : qi_album_uri (dest);
        if (zone) {
            if (!g_list_store_find (qi_albums, dest, &index)) return FALSE;
            index += zone > 0;
            if (from < index) index--;
        }
    }
    if (!qi_can_place (item, parent)) return FALSE;
    if (!dest) gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (gtk_widget_get_first_child (row)), TRUE);
    gpointer collapsed = dest ? g_object_get_data (G_OBJECT (dest), "collapsed") : NULL;
    if (dest && !zone) g_object_set_data (G_OBJECT (dest), "collapsed", NULL);
    const char *error = qi_move (item, parent, index);
    if (error && dest) g_object_set_data (G_OBJECT (dest), "collapsed", collapsed);
    if (error) qi_album_notice (row, error, NULL, 0);
    return !error;
}

static void
qi_drop_controller (GtkWidget *widget, GtkWidget *row)
{
    GtkDropTarget *drop = gtk_drop_target_new (GTK_TYPE_STRING_OBJECT, GDK_ACTION_MOVE);
    gtk_drop_target_set_preload (drop, TRUE);
    g_signal_connect (drop, "motion", G_CALLBACK (qi_drag_motion), row);
    g_signal_connect (drop, "leave", G_CALLBACK (qi_drop_leave), row);
    g_signal_connect (drop, "drop", G_CALLBACK (qi_album_drop), row);
    gtk_widget_add_controller (widget, GTK_EVENT_CONTROLLER (drop));
}

static GtkWidget *
qi_album_row (gpointer data, gpointer unused)
{
    GtkStringObject *item = data;
    GtkWidget *row = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 4);
    g_object_set_data_full (G_OBJECT (row), "album", g_object_ref (item), g_object_unref);
    g_autoptr(GSimpleActionGroup) group = g_simple_action_group_new ();
    g_autoptr(GSimpleAction) action = g_simple_action_new ("run", G_VARIANT_TYPE_STRING);
    g_signal_connect_object (action, "activate", G_CALLBACK (qi_album_action), row, 0);
    g_action_map_add_action (G_ACTION_MAP (group), G_ACTION (action));
    gtk_widget_insert_action_group (row, "album", G_ACTION_GROUP (group));

    GtkWidget *stack = gtk_stack_new ();
    g_object_set_data (G_OBJECT (row), "stack", stack);
    gtk_widget_set_hexpand (stack, TRUE);
    gtk_box_append (GTK_BOX (row), stack);
    GtkWidget *open = gtk_button_new ();
    gtk_widget_add_css_class (open, "qi-album");
    gtk_actionable_set_detailed_action_name (GTK_ACTIONABLE (open), "album.run::open");
    GtkWidget *line = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 8);
    int id = qi_builtin (item);
    const char *title = id < 0 ? gtk_string_object_get_string (item) :
        qi_label (qi_items[id][1], qi_items[id][2], qi_items[id][3]);
    GtkWidget *name = gtk_label_new (title);
    gtk_label_set_ellipsize (GTK_LABEL (name), PANGO_ELLIPSIZE_END);
    gtk_label_set_xalign (GTK_LABEL (name), 0);
    gtk_widget_set_hexpand (name, TRUE);
    gtk_box_append (GTK_BOX (line), qi_picture (id < 0 ? "folder" : qi_items[id][0], 19));
    gtk_box_append (GTK_BOX (line), name);
    gtk_button_set_child (GTK_BUTTON (open), line);
    if (id < 0) {
        g_autoptr(GFile) file = g_file_new_for_uri (qi_album_uri (item));
        g_autofree char *path = g_file_get_parse_name (file);
        gtk_widget_set_tooltip_text (open, path);
        for (guint i = 0; i < g_list_model_get_n_items (G_LIST_MODEL (qi_albums)); i++) {
            g_autoptr(GtkStringObject) child = g_list_model_get_item (G_LIST_MODEL (qi_albums), i);
            if (!g_str_equal (qi_parent (child), qi_album_uri (item))) continue;
            GtkWidget *expand = gtk_button_new ();
            gtk_button_set_child (GTK_BUTTON (expand), qi_picture ("chevron_right", 14));
            gtk_widget_add_css_class (expand, "qi-album-add");
            if (!g_object_get_data (G_OBJECT (item), "collapsed")) gtk_widget_add_css_class (expand, "qi-expanded");
            gtk_actionable_set_detailed_action_name (GTK_ACTIONABLE (expand), "album.run::expand");
            gtk_widget_set_tooltip_text (expand, title);
            gtk_box_append (GTK_BOX (row), expand);
            break;
        }
    }
    g_object_set_data (G_OBJECT (row), "section", GINT_TO_POINTER (id + 1));
    gtk_stack_add_named (GTK_STACK (stack), open, "open");
    GtkWidget *entry = gtk_entry_new ();
    gtk_editable_set_width_chars (GTK_EDITABLE (entry), 1);
    gtk_widget_set_valign (entry, GTK_ALIGN_CENTER);
    gtk_entry_set_max_length (GTK_ENTRY (entry), 255);
    gtk_stack_add_named (GTK_STACK (stack), entry, "edit");
    g_signal_connect (entry, "activate", G_CALLBACK (qi_album_rename), row);
    GtkEventController *keys = gtk_event_controller_key_new ();
    g_signal_connect (keys, "key-pressed", G_CALLBACK (qi_album_keypress), stack);
    gtk_widget_add_controller (entry, keys);

    GtkGesture *click = gtk_gesture_click_new ();
    gtk_gesture_single_set_button (GTK_GESTURE_SINGLE (click), GDK_BUTTON_SECONDARY);
    g_signal_connect (click, "pressed", G_CALLBACK (qi_album_popup), row);
    gtk_widget_add_controller (row, GTK_EVENT_CONTROLLER (click));
    GtkEventController *context = gtk_event_controller_key_new ();
    g_signal_connect (context, "key-pressed", G_CALLBACK (qi_context_key), row);
    gtk_widget_add_controller (row, context);
    GtkDragSource *drag = gtk_drag_source_new ();
    gtk_drag_source_set_actions (drag, GDK_ACTION_MOVE);
    g_signal_connect (drag, "prepare", G_CALLBACK (qi_album_drag), row);
    gtk_widget_add_controller (open, GTK_EVENT_CONTROLLER (drag));
    qi_drop_controller (row, row);
    return row;
}
