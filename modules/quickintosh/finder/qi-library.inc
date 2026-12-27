#include <glib/gstdio.h>
#include "qi-albums.inc"
/* This navigation belongs to the current folder and tab. Returning to the
 * file grid restores Nautilus' own places, devices, mounts and bookmarks. */
typedef enum {
    QI_LIBRARY, QI_COLLECTIONS, QI_FAVORITES, QI_SAVED, QI_VIDEOS, QI_SHOTS,
    QI_TRASH, QI_HIDDEN, QI_DUPLICATES, QI_MODIFIED
} QiSection;

static gboolean
qi_in_section (QiGallery *gallery, NautilusFile *file)
{
    gint64 cutoff = gallery->cutoff;
    switch (gallery->section) {
        case QI_FAVORITES: {
            g_autofree char *uri = nautilus_file_get_uri (file);
            return nautilus_tag_manager_file_is_starred (nautilus_tag_manager_get (), uri);
        }
        case QI_SAVED: {
            time_t created = nautilus_file_get_btime (file);
            return (created ? created : nautilus_file_get_mtime (file)) >= cutoff;
        }
        case QI_VIDEOS: return g_str_has_prefix (nautilus_file_get_mime_type (file), "video/");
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
qi_change_section (GtkListBox *box, GtkListBoxRow *row, NautilusFilesView *view)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    if (!row || !g) return;
    int next = GPOINTER_TO_INT (g_object_get_data (G_OBJECT (row), "section"));
    if (next == QI_TRASH) {
        gtk_widget_activate_action (GTK_WIDGET (view), "slot.open-location", "s", "trash:///");
        return;
    }
    g->section = next;
    g->cutoff = g_get_real_time () / G_USEC_PER_SEC - 30 * 86400;
    gtk_label_set_text (GTK_LABEL (g->title), g_object_get_data (G_OBJECT (row), "title"));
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
}

static void
qi_section_heading (GtkListBox *list, const char *title)
{
    GtkWidget *row = gtk_list_box_row_new ();
    GtkWidget *label = gtk_label_new (title);
    gtk_label_set_xalign (GTK_LABEL (label), 0);
    gtk_widget_add_css_class (row, "qi-heading");
    gtk_list_box_row_set_selectable (GTK_LIST_BOX_ROW (row), FALSE);
    gtk_list_box_row_set_activatable (GTK_LIST_BOX_ROW (row), FALSE);
    gtk_list_box_row_set_child (GTK_LIST_BOX_ROW (row), label);
    gtk_list_box_append (list, row);
}

static void
qi_albums_changed (GtkToggleButton *button, const char *path)
{
    if (gtk_toggle_button_get_active (button))
        g_remove (path);
    else
        g_file_set_contents (path, "collapsed", -1, NULL);
}

static GtkWidget *
qi_library (NautilusFilesView *view)
{
    const char *items[][4] = {
        {"library-photo","Photo Library","Fototeca","Fototeca"},
        {"library","Collections","Coleções","Colecciones"},
        {"heart","Favorites","Favoritos","Favoritos"},
        {"download","Recently Saved","Salvos recentemente","Guardados hace poco"},
        {"video","Videos","Vídeos","Vídeos"},
        {"camera","Screenshots","Capturas de tela","Capturas de pantalla"},
        {"trash","Recently Deleted","Apagados recentemente","Eliminados hace poco"},
        {"eye-off","Hidden","Ocultos","Ocultos"},
        {"copy","Duplicates","Duplicados","Duplicados"},
        {"list","Recently Edited","Editados recentemente","Editados hace poco"}
    };
    GtkWidget *scroll = gtk_scrolled_window_new ();
    gtk_scrolled_window_set_policy (GTK_SCROLLED_WINDOW (scroll), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    qi_track_scroll (GTK_SCROLLED_WINDOW (scroll));
    GtkListBox *list = GTK_LIST_BOX (gtk_list_box_new ());
    gtk_widget_add_css_class (GTK_WIDGET (list), "qi-library");
    gtk_list_box_set_selection_mode (list, GTK_SELECTION_BROWSE);
    gtk_scrolled_window_set_child (GTK_SCROLLED_WINDOW (scroll), GTK_WIDGET (list));
    for (int i = 0; i < G_N_ELEMENTS (items); ++i) {
        if (i == QI_FAVORITES)
            qi_section_heading (list, qi_label ("Pinned", "Fixados", "Fijados"));
        if (i == QI_HIDDEN) {
            GtkWidget *toggle = gtk_toggle_button_new ();
            GtkWidget *header = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 6);
            GtkWidget *title = gtk_label_new (qi_label ("Albums", "Álbuns", "Álbumes"));
            gtk_widget_set_hexpand (title, TRUE);
            gtk_label_set_xalign (GTK_LABEL (title), 0);
            gtk_box_append (GTK_BOX (header), title);
            gtk_box_append (GTK_BOX (header), qi_picture ("chevron_right", 14));
            gtk_button_set_child (GTK_BUTTON (toggle), header);
            gtk_widget_add_css_class (toggle, "qi-albums");
            GtkWidget *controls = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 4);
            gtk_widget_set_hexpand (toggle, TRUE);
            gtk_box_append (GTK_BOX (controls), toggle);
            GtkWidget *add = gtk_button_new ();
            gtk_button_set_child (GTK_BUTTON (add), qi_picture ("plus", 15));
            gtk_widget_add_css_class (add, "qi-album-add");
            gtk_widget_set_tooltip_text (add, qi_label ("Add to Albums", "Adicionar aos Álbuns", "Añadir a Álbumes"));
            g_signal_connect_object (add, "clicked", G_CALLBACK (qi_album_choose), toggle, 0);
            gtk_box_append (GTK_BOX (controls), add);
            gtk_list_box_append (list, controls);
            GtkWidget *heading = gtk_widget_get_parent (controls);
            gtk_widget_add_css_class (heading, "qi-heading");
            gtk_list_box_row_set_selectable (GTK_LIST_BOX_ROW (heading), FALSE);
            gtk_list_box_row_set_activatable (GTK_LIST_BOX_ROW (heading), FALSE);
            g_autofree char *dir = g_build_filename (g_get_user_state_dir (), "quickintosh", NULL);
            g_mkdir_with_parents (dir, 0700);
            char *path = g_build_filename (dir, "finder-albums-collapsed", NULL);
            g_object_set_data_full (G_OBJECT (toggle), "qi-state", path, g_free);
            gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (toggle), !g_file_test (path, G_FILE_TEST_EXISTS));
            g_signal_connect (toggle, "toggled", G_CALLBACK (qi_albums_changed), path);
            qi_album_init ();
            GtkWidget *albums = gtk_list_box_new ();
            gtk_widget_add_css_class (albums, "qi-album-list");
            gtk_list_box_set_selection_mode (GTK_LIST_BOX (albums), GTK_SELECTION_NONE);
            gtk_list_box_bind_model (GTK_LIST_BOX (albums), G_LIST_MODEL (qi_albums), qi_album_row, NULL, NULL);
            gtk_list_box_append (list, albums);
            GtkWidget *container = gtk_widget_get_parent (albums);
            gtk_widget_add_css_class (container, "qi-album-container");
            gtk_list_box_row_set_selectable (GTK_LIST_BOX_ROW (container), FALSE);
            gtk_list_box_row_set_activatable (GTK_LIST_BOX_ROW (container), FALSE);
            g_object_bind_property (toggle, "active", container, "visible", G_BINDING_SYNC_CREATE);
            qi_section_heading (list, qi_label ("Other", "Outros", "Otros"));
        }
        const char *title = qi_label (items[i][1], items[i][2], items[i][3]);
        GtkWidget *row = gtk_list_box_row_new ();
        GtkWidget *line = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 8);
        GtkWidget *name = gtk_label_new (title);
        gtk_label_set_ellipsize (GTK_LABEL (name), PANGO_ELLIPSIZE_END);
        gtk_box_append (GTK_BOX (line), qi_picture (items[i][0], 21));
        gtk_box_append (GTK_BOX (line), name);
        gtk_list_box_row_set_child (GTK_LIST_BOX_ROW (row), line);
        g_object_set_data (G_OBJECT (row), "section", GINT_TO_POINTER (i));
        g_object_set_data (G_OBJECT (row), "title", (gpointer) title);
        gtk_list_box_append (list, row);
        if (!i) gtk_list_box_select_row (list, GTK_LIST_BOX_ROW (row));
    }
    g_signal_connect_object (list, "row-selected", G_CALLBACK (qi_change_section), view, 0);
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
