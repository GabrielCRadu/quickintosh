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
    GtkStack *stack = GTK_STACK (gtk_widget_get_first_child (row));
    if (g_str_equal (op, "rename")) {
        GtkWidget *entry = gtk_stack_get_child_by_name (stack, "edit");
        gtk_editable_set_text (GTK_EDITABLE (entry), gtk_string_object_get_string (item));
        gtk_stack_set_visible_child (stack, entry);
        gtk_widget_grab_focus (entry);
        gtk_editable_select_region (GTK_EDITABLE (entry), 0, -1);
    } else if (g_str_equal (op, "remove")) {
        const char *error = qi_album_edit (item, NULL, index);
        qi_album_notice (list, error ? error : qi_label ("Removed from Albums", "Pasta removida de Álbuns", "Carpeta eliminada de Álbumes"),
                         error ? NULL : item, index);
    } else if (g_str_equal (op, "up") || g_str_equal (op, "down")) {
        guint target = g_str_equal (op, "up") ? (index ? index - 1 : 0) : index + 1;
        const char *error = qi_album_edit (item, item, target);
        qi_album_notice (list, error, NULL, 0);
    } else {
        g_autoptr(GFile) file = g_file_new_for_uri (qi_album_uri (item));
        if (!qi_album_available (row, file)) return;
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

static void
qi_album_popup (GtkGestureClick *gesture, int n, double x, double y, GtkMenuButton *menu)
{
    gtk_gesture_set_state (GTK_GESTURE (gesture), GTK_EVENT_SEQUENCE_CLAIMED);
    gtk_menu_button_popup (menu);
}

static GdkContentProvider *
qi_album_drag (GtkDragSource *source, double x, double y, GtkWidget *row)
{
    return gdk_content_provider_new_typed (GTK_TYPE_STRING_OBJECT, qi_row_album (row));
}

static gboolean
qi_album_drop (GtkDropTarget *target, const GValue *value, double x, double y, GtkWidget *row)
{
    GtkStringObject *item = g_value_get_object (value);
    guint index;
    if (!g_list_store_find (qi_albums, qi_row_album (row), &index) || item == qi_row_album (row)) return FALSE;
    const char *error = qi_album_edit (item, item, index);
    if (error) qi_album_notice (row, error, NULL, 0);
    return !error;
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
    gtk_widget_set_hexpand (stack, TRUE);
    gtk_box_append (GTK_BOX (row), stack);
    GtkWidget *open = gtk_button_new ();
    gtk_widget_add_css_class (open, "qi-album");
    gtk_actionable_set_detailed_action_name (GTK_ACTIONABLE (open), "album.run::open");
    GtkWidget *line = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *name = gtk_label_new (gtk_string_object_get_string (item));
    gtk_label_set_ellipsize (GTK_LABEL (name), PANGO_ELLIPSIZE_END);
    gtk_label_set_xalign (GTK_LABEL (name), 0);
    gtk_widget_set_hexpand (name, TRUE);
    gtk_box_append (GTK_BOX (line), qi_picture ("folder", 19));
    gtk_box_append (GTK_BOX (line), name);
    gtk_button_set_child (GTK_BUTTON (open), line);
    g_autoptr(GFile) file = g_file_new_for_uri (qi_album_uri (item));
    g_autofree char *path = g_file_get_parse_name (file);
    gtk_widget_set_tooltip_text (open, path);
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

    GtkWidget *menu = gtk_menu_button_new ();
    gtk_menu_button_set_child (GTK_MENU_BUTTON (menu), qi_picture ("dots", 16));
    gtk_widget_set_tooltip_text (menu, qi_label ("Album options", "Opções do álbum", "Opciones del álbum"));
    gtk_widget_add_css_class (menu, "qi-album-menu");
    gtk_box_append (GTK_BOX (row), menu);
    g_autoptr(GMenu) model = g_menu_new ();
    g_menu_append (model, qi_label ("Open in New Tab", "Abrir em nova aba", "Abrir en otra pestaña"), "album.run::tab");
    g_menu_append (model, qi_label ("Show in Finder", "Mostrar no Finder", "Mostrar en Finder"), "album.run::reveal");
    g_menu_append (model, qi_label ("Rename in Albums", "Renomear em Álbuns", "Renombrar en Álbumes"), "album.run::rename");
    guint index;
    if (g_list_store_find (qi_albums, item, &index)) {
        if (index) g_menu_append (model, qi_label ("Move Up", "Mover para cima", "Subir"), "album.run::up");
        if (index + 1 < g_list_model_get_n_items (G_LIST_MODEL (qi_albums)))
            g_menu_append (model, qi_label ("Move Down", "Mover para baixo", "Bajar"), "album.run::down");
    }
    g_autoptr(GMenu) remove = g_menu_new ();
    g_menu_append (remove, qi_label ("Remove from Albums", "Remover de Álbuns", "Eliminar de Álbumes"), "album.run::remove");
    g_menu_append_section (model, NULL, G_MENU_MODEL (remove));
    gtk_menu_button_set_menu_model (GTK_MENU_BUTTON (menu), G_MENU_MODEL (model));
    GtkGesture *click = gtk_gesture_click_new ();
    gtk_gesture_single_set_button (GTK_GESTURE_SINGLE (click), GDK_BUTTON_SECONDARY);
    g_signal_connect (click, "pressed", G_CALLBACK (qi_album_popup), menu);
    gtk_widget_add_controller (row, GTK_EVENT_CONTROLLER (click));
    GtkDragSource *drag = gtk_drag_source_new ();
    gtk_drag_source_set_actions (drag, GDK_ACTION_MOVE);
    g_signal_connect (drag, "prepare", G_CALLBACK (qi_album_drag), row);
    gtk_widget_add_controller (open, GTK_EVENT_CONTROLLER (drag));
    GtkDropTarget *drop = gtk_drop_target_new (GTK_TYPE_STRING_OBJECT, GDK_ACTION_MOVE);
    g_signal_connect (drop, "drop", G_CALLBACK (qi_album_drop), row);
    gtk_widget_add_controller (open, GTK_EVENT_CONTROLLER (drop));
    return row;
}
