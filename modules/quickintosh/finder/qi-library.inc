#include <glib/gstdio.h>

/* Per-tab navigation with shared shortcut ordering. */
typedef enum {
    QI_LIBRARY, QI_COLLECTIONS, QI_FAVORITES, QI_SAVED, QI_VIDEOS, QI_SHOTS,
    QI_TRASH, QI_HIDDEN, QI_DUPLICATES, QI_MODIFIED, QI_HOME
} QiSection;
static const char *qi_items[][4] = {
        {"library-photo","Photo Library","Fototeca","Fototeca"},
        {"library","Collections","Coleções","Colecciones"},
        {"heart","Favorites","Favoritos","Favoritos"},
        {"download","Recently Saved","Salvos recentemente","Guardados hace poco"},
        {"video","Videos","Vídeos","Vídeos"},
        {"camera","Screenshots","Capturas de tela","Capturas de pantalla"},
        {"trash","Recently Deleted","Apagados recentemente","Eliminados hace poco"},
        {"eye-off","Hidden","Ocultos","Ocultos"},
        {"copy","Duplicates","Duplicados","Duplicados"},
        {"list","Recently Edited","Editados recentemente","Editados hace poco"},
        {"folder","Home","Pasta pessoal","Carpeta personal"}
};

static void qi_open_section (NautilusFilesView *, int);
static void qi_mode (GSimpleAction *, GVariant *, gpointer);
#include "qi-albums.inc"

static gboolean
qi_in_section (QiGallery *gallery, NautilusFile *file)
{
    gint64 cutoff = gallery->cutoff;
    switch (gallery->section) {
        case QI_SAVED: {
            time_t created = nautilus_file_get_btime (file);
            return (created ? created : nautilus_file_get_mtime (file)) >= cutoff;
        }
        case QI_SHOTS: {
            g_autofree char *title = g_utf8_casefold (nautilus_file_get_display_name (file), -1);
            return strstr (title, "screenshot") || strstr (title, "captura") ||
                   strstr (title, "quickshot") || strstr (title, "screen shot");
        }
        case QI_HIDDEN: return nautilus_file_is_hidden_file (file);
        case QI_MODIFIED: return nautilus_file_get_mtime (file) >= cutoff;
        case QI_DUPLICATES: return g_hash_table_contains (gallery->duplicates, file);
        default: return TRUE;
    }
}

static void qi_caption (NautilusFilesView *view);
static void qi_find_duplicates (NautilusFilesView *view);

static void
qi_open_section (NautilusFilesView *view, int next)
{
    if (next == QI_TRASH || next == QI_FAVORITES || next == QI_VIDEOS || next == QI_HOME) {
        const char *path = next == QI_HOME ? g_get_home_dir () : g_get_user_special_dir (G_USER_DIRECTORY_VIDEOS);
        g_autofree char *uri = next == QI_TRASH ? g_strdup ("trash:///") :
                               next == QI_FAVORITES ? g_strdup ("starred:///") :
                               path ? g_filename_to_uri (path, NULL, NULL) : NULL;
        if (!uri) {
            qi_album_notice (GTK_WIDGET (view), qi_label ("Folder unavailable", "Pasta indisponível", "Carpeta no disponible"), NULL, 0);
            return;
        }
        qi_leave_gallery (view);
        gtk_widget_activate_action (GTK_WIDGET (view), "slot.open-location", "s", uri);
        return;
    }
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    if (!g) {
        g_autoptr(GVariant) mode = g_variant_ref_sink (g_variant_new_string ("gallery"));
        qi_mode (NULL, mode, view);
        g = g_object_get_data (G_OBJECT (view), "qi-gallery");
        if (!g) return;
    }
    g->section = next;
    gboolean folders = next == QI_COLLECTIONS || next == QI_HIDDEN;
    gtk_widget_set_visible (g->strip, !folders);
    gtk_widget_set_visible (g_object_get_data (G_OBJECT (g->bar), "photo-tools"), !folders);
    gtk_widget_set_visible (g_object_get_data (G_OBJECT (g->bar), "photo-filter"), !folders);
    g_object_set_data (G_OBJECT (view->list_base), "qi-folders", GINT_TO_POINTER (folders));
    gtk_range_set_value (g->scale, folders ? 96 : 184);
    g_object_notify (G_OBJECT (view->list_base), "icon-size");
    gtk_widget_queue_resize (GTK_WIDGET (view->list_base));
    nautilus_view_model_set_sorter (view->model, folders ? g->order : g->dates);
    g->cutoff = g_get_real_time () / G_USEC_PER_SEC - 30 * 86400;
    gtk_label_set_text (GTK_LABEL (g->title), qi_label (qi_items[next][1], qi_items[next][2], qi_items[next][3]));
    gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (gtk_widget_get_last_child (g->strip)), TRUE);
    gtk_drop_down_set_selected (g->picker, 0);
    if (next == QI_DUPLICATES) qi_find_duplicates (view);
    gboolean hidden = next == QI_HIDDEN || g->initial_hidden;
    if (view->show_hidden_files != hidden && view->directory) {
        view->show_hidden_files = hidden;
        load_directory (view, view->directory);
    }
    gtk_filter_changed (GTK_FILTER (g->media), GTK_FILTER_CHANGE_DIFFERENT);
    qi_caption (view);
    qi_highlight (view);
}

static void
qi_albums_changed (GtkToggleButton *button, const char *path)
{
    if (gtk_toggle_button_get_active (button))
        g_remove (path);
    else
        g_file_set_contents (path, "collapsed", -1, NULL);
}

static gboolean
qi_is_current (NautilusFilesView *view, GtkStringObject *item)
{
    if (!view) return FALSE;
    QiGallery *gallery = g_object_get_data (G_OBJECT (view), "qi-gallery");
    int section = qi_builtin (item);
    if (gallery) return section == gallery->section;
    if (!view->location) return FALSE;
    if (section == QI_TRASH) return g_file_has_uri_scheme (view->location, "trash");
    if (section == QI_FAVORITES) return g_file_has_uri_scheme (view->location, "starred");
    const char *path = section == QI_HOME ? g_get_home_dir () :
                       section == QI_VIDEOS ? g_get_user_special_dir (G_USER_DIRECTORY_VIDEOS) : NULL;
    if (section >= 0 && !path) return FALSE;
    g_autoptr(GFile) folder = path ? g_file_new_for_path (path) : g_file_new_for_uri (qi_album_uri (item));
    return g_file_equal (folder, view->location);
}

static void
qi_highlight (NautilusFilesView *view)
{
    GtkWidget *scroll = g_object_get_data (G_OBJECT (view), "qi-library");
    if (!scroll) return;
    GtkWidget *box = g_object_get_data (G_OBJECT (scroll), "library-box");
    for (GtkWidget *list = gtk_widget_get_first_child (box); list; list = gtk_widget_get_next_sibling (list)) {
        if (!GTK_IS_LIST_BOX (list)) continue;
        for (GtkWidget *r = gtk_widget_get_first_child (list); r; r = gtk_widget_get_next_sibling (r)) {
            if (!GTK_IS_LIST_BOX_ROW (r)) continue;
            GtkStringObject *item = qi_row_album (gtk_list_box_row_get_child (GTK_LIST_BOX_ROW (r)));
            if (qi_is_current (view, item)) gtk_widget_add_css_class (r, "qi-active");
            else gtk_widget_remove_css_class (r, "qi-active");
        }
    }
}

static void
qi_show_places (GtkButton *button, gpointer unused)
{
    GtkStack *stack = g_object_get_data (G_OBJECT (gtk_widget_get_root (GTK_WIDGET (button))), "qi-places");
    if (stack) gtk_stack_set_visible_child_name (stack, "places");
}

static void
qi_append_children (GtkListBox *list, const char *parent, guint depth)
{
    for (guint i = 0; i < g_list_model_get_n_items (G_LIST_MODEL (qi_albums)); i++) {
        g_autoptr(GtkStringObject) item = g_list_model_get_item (G_LIST_MODEL (qi_albums), i);
        if (!g_str_equal (qi_parent (item), parent)) continue;
        GtkWidget *row = qi_album_row (item, list);
        gtk_widget_set_margin_start (row, MIN (depth, 5) * 13);
        gtk_list_box_append (list, row);
        if (qi_is_current (g_object_get_data (G_OBJECT (list), "owner"), item))
            gtk_widget_add_css_class (gtk_widget_get_parent (row), "qi-active");
        gtk_list_box_row_set_activatable (GTK_LIST_BOX_ROW (gtk_widget_get_parent (row)), FALSE);
        if (!g_object_get_data (G_OBJECT (item), "collapsed") && qi_builtin (item) < 0)
            qi_append_children (list, qi_album_uri (item), depth + 1);
    }
}

static void
qi_refresh_group (GtkListBox *list)
{
    gtk_list_box_remove_all (list);
    qi_append_children (list, g_object_get_data (G_OBJECT (list), "group"), 0);
}

static void
qi_detach_list (GtkListBox *list)
{
    g_object_set_data (G_OBJECT (list), "owner", NULL);
}

static GtkWidget *
qi_library (NautilusFilesView *view)
{
    qi_album_init ();
    GtkWidget *scroll = gtk_scrolled_window_new ();
    gtk_scrolled_window_set_policy (GTK_SCROLLED_WINDOW (scroll), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    qi_track_scroll (GTK_SCROLLED_WINDOW (scroll));
    GtkWidget *box = gtk_box_new (GTK_ORIENTATION_VERTICAL, 0);
    g_object_set_data (G_OBJECT (scroll), "library-box", box);
    gtk_widget_add_css_class (box, "qi-library");
    gtk_scrolled_window_set_child (GTK_SCROLLED_WINDOW (scroll), box);
    for (guint i = 0; i < 3; i++) {
        GtkWidget *header = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 4);
        gtk_widget_add_css_class (header, "qi-heading");
        gtk_box_append (GTK_BOX (box), header);
        GtkWidget *toggle = gtk_toggle_button_new ();
        GtkWidget *label = gtk_label_new (qi_group_name (i));
        gtk_label_set_xalign (GTK_LABEL (label), 0);
        gtk_widget_set_hexpand (label, TRUE);
        GtkWidget *line = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 6);
        gtk_box_append (GTK_BOX (line), label);
        gtk_box_append (GTK_BOX (line), qi_picture ("chevron_right", 14));
        gtk_button_set_child (GTK_BUTTON (toggle), line);
        gtk_widget_set_hexpand (toggle, TRUE);
        gtk_widget_add_css_class (toggle, "qi-albums");
        gtk_box_append (GTK_BOX (header), toggle);
        g_autofree char *dir = g_build_filename (g_get_user_state_dir (), "quickintosh", NULL);
        g_mkdir_with_parents (dir, 0700);
        char *path = g_strdup_printf ("%s/finder-%s-collapsed", dir, qi_groups[i]);
        g_object_set_data_full (G_OBJECT (toggle), "qi-state", path, g_free);
        gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (toggle), !g_file_test (path, G_FILE_TEST_EXISTS));
        g_signal_connect (toggle, "toggled", G_CALLBACK (qi_albums_changed), path);
        if (i == 1) {
            GtkWidget *add = gtk_button_new ();
            gtk_button_set_child (GTK_BUTTON (add), qi_picture ("plus", 15));
            gtk_widget_add_css_class (add, "qi-album-add");
            gtk_widget_set_tooltip_text (add, qi_label ("Add to Albums", "Adicionar aos Álbuns", "Añadir a Álbumes"));
            g_signal_connect_object (add, "clicked", G_CALLBACK (qi_album_choose), toggle, 0);
            gtk_box_append (GTK_BOX (header), add);
        }
        GtkWidget *list = gtk_list_box_new ();
        g_object_set_data (G_OBJECT (list), "group", (gpointer) qi_groups[i]);
        g_object_set_data (G_OBJECT (list), "owner", view);
        g_signal_connect_object (view, "destroy", G_CALLBACK (qi_detach_list), list, G_CONNECT_SWAPPED);
        gtk_widget_add_css_class (list, i == 1 ? "qi-album-list" : "qi-shortcuts");
        gtk_list_box_set_selection_mode (GTK_LIST_BOX (list), GTK_SELECTION_NONE);
        gtk_box_append (GTK_BOX (box), list);
        g_object_bind_property (toggle, "active", list, "visible", G_BINDING_SYNC_CREATE);
        g_object_set_data (G_OBJECT (header), "group", (gpointer) qi_groups[i]);
        qi_drop_controller (header, header);
        g_signal_connect_object (qi_albums, "items-changed", G_CALLBACK (qi_refresh_group), list, G_CONNECT_SWAPPED);
        qi_refresh_group (GTK_LIST_BOX (list));
    }
    GtkWidget *places = gtk_button_new_with_label (qi_label ("Locations", "Locais", "Lugares"));
    gtk_widget_add_css_class (places, "flat");
    g_signal_connect (places, "clicked", G_CALLBACK (qi_show_places), NULL);
    gtk_box_append (GTK_BOX (box), places);
    return scroll;
}

/* Compare only same-size local media on demand. Read in bounded blocks and
 * return references to the current tab on the main thread. */
typedef struct { char *path; guint index; gboolean duplicate; } QiCandidate;
static void
qi_release_candidate (gpointer data)
{
    QiCandidate *candidate = data;
    g_free (candidate->path);
    g_free (candidate);
}

static void
qi_match_files (GTask *task, gpointer source, gpointer data, GCancellable *cancel)
{
    GPtrArray *candidates = data;
    g_autoptr(GHashTable) seen = g_hash_table_new_full (g_str_hash, g_str_equal, g_free, NULL);
    guint8 buffer[65536];
    for (guint i = 0; i < candidates->len; ++i) {
        if (g_task_return_error_if_cancelled (task)) return;
        QiCandidate *item = g_ptr_array_index (candidates, i);
        g_autoptr(GFile) file = g_file_new_for_path (item->path);
        g_autoptr(GFileInputStream) stream = g_file_read (file, cancel, NULL);
        if (!stream) continue;
        g_autoptr(GChecksum) sum = g_checksum_new (G_CHECKSUM_SHA256);
        gssize count;
        while ((count = g_input_stream_read (G_INPUT_STREAM (stream), buffer, sizeof buffer, cancel, NULL)) > 0)
            g_checksum_update (sum, buffer, count);
        if (count < 0) continue;
        const char *key = g_checksum_get_string (sum);
        QiCandidate *match = g_hash_table_lookup (seen, key);
        if (match) match->duplicate = item->duplicate = TRUE;
        else g_hash_table_insert (seen, g_strdup (key), item);
    }
    g_task_return_boolean (task, TRUE);
}

static void
qi_matches_ready (GObject *source, GAsyncResult *result, gpointer user_data)
{
    g_autoptr(GPtrArray) files = user_data;
    GTask *task = G_TASK (result);
    QiGallery *g = g_object_get_data (source, "qi-gallery");
    if (!g_task_propagate_boolean (task, NULL) || !g || g_task_get_cancellable (task) != g->scan) return;
    GPtrArray *candidates = g_task_get_task_data (task);
    for (guint i = 0; i < candidates->len; ++i) {
        QiCandidate *item = g_ptr_array_index (candidates, i);
        if (item->duplicate)
            g_hash_table_add (g->duplicates, g_object_ref (g_ptr_array_index (files, item->index)));
    }
    if (g->section == QI_DUPLICATES) {
        gtk_filter_changed (GTK_FILTER (g->media), GTK_FILTER_CHANGE_DIFFERENT);
        qi_caption (g->owner);
    }
}

static void
qi_find_duplicates (NautilusFilesView *view)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    g_cancellable_cancel (g->scan);
    g_clear_object (&g->scan);
    g->scan = g_cancellable_new ();
    g_hash_table_remove_all (g->duplicates);
    g_autolist(NautilusFile) entries = nautilus_directory_get_file_list (view->directory);
    g_autoptr(GHashTable) sizes = g_hash_table_new (g_direct_hash, g_direct_equal);
    for (GList *l = entries; l; l = l->next) {
        if (!qi_is_media (l->data)) continue;
        gpointer key = GSIZE_TO_POINTER (nautilus_file_get_size (l->data));
        g_hash_table_insert (sizes, key, GINT_TO_POINTER (1 + GPOINTER_TO_INT (g_hash_table_lookup (sizes, key))));
    }
    GPtrArray *files = g_ptr_array_new_with_free_func (g_object_unref);
    GPtrArray *candidates = g_ptr_array_new_with_free_func (qi_release_candidate);
    for (GList *l = entries; l; l = l->next) {
        if (!qi_is_media (l->data) || nautilus_file_get_file_type (l->data) != G_FILE_TYPE_REGULAR) continue;
        gpointer key = GSIZE_TO_POINTER (nautilus_file_get_size (l->data));
        if (GPOINTER_TO_INT (g_hash_table_lookup (sizes, key)) < 2) continue;
        g_autoptr(GFile) local = nautilus_file_get_location (l->data);
        if (!g_file_is_native (local)) continue;
        QiCandidate *candidate = g_new0 (QiCandidate, 1);
        candidate->path = g_file_get_path (local);
        candidate->index = files->len;
        g_ptr_array_add (files, g_object_ref (l->data));
        g_ptr_array_add (candidates, candidate);
    }
    g_autoptr(GTask) task = g_task_new (view, g->scan, qi_matches_ready, files);
    g_task_set_task_data (task, candidates, (GDestroyNotify) g_ptr_array_unref);
    g_task_run_in_thread (task, qi_match_files);
}
