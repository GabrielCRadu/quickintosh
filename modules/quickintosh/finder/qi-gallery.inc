/* One view per tab. Reuse the thumbnailer, focus, selection, drag sources and
 * Quick Look integration of the live grid. No separate file library. */
#include <libexif/exif-data.h>
#include "qi-lens.inc"
#include "nautilus-history-controls.h"
void qi_sync_toolbar (GtkRoot *);

typedef struct {
    GtkWidget *strip, *bar, *subtitle;
    NautilusFilesView *owner;
    GtkRange *scale;
    GtkFilter *base;
    GtkSorter *order, *dates;
    GtkCustomFilter *media;
    GtkDropDown *period;
    GtkStringList *labels;
    GCancellable *cancel;
    int group, key, kind, section;
    gboolean initial_hidden;
    gint64 cutoff;
    GtkWidget *title;
    GtkDropDown *picker;
    GCancellable *scan;
    GHashTable *duplicates;
} QiGallery;

static const char *
qi_label (const char *en, const char *pt, const char *es)
{
    const char *lang = g_get_language_names ()[0];
    return g_str_has_prefix (lang, "pt") ? pt : g_str_has_prefix (lang, "es") ? es : en;
}

static void
qi_free_gallery (gpointer data)
{
    QiGallery *gallery = data;
    g_cancellable_cancel (gallery->scan);
    g_clear_object (&gallery->scan);
    g_hash_table_unref (gallery->duplicates);
    g_cancellable_cancel (gallery->cancel);
    g_clear_object (&gallery->cancel);
    g_clear_object (&gallery->media);
    g_clear_object (&gallery->base);
    g_clear_object (&gallery->order);
    g_clear_object (&gallery->dates);
    g_free (gallery);
}

static void qi_highlight (NautilusFilesView *);

static void
qi_leave_gallery (NautilusFilesView *view)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    if (!g) return;
    nautilus_view_model_set_filter (view->model, g->base);
    nautilus_view_model_set_sorter (view->model, g->order);
    g_object_set_data (G_OBJECT (view), "qi-bar", NULL);
    g_object_set_data (G_OBJECT (view->list_base), "qi-folders", NULL);
    gboolean reload = view->show_hidden_files != g->initial_hidden;
    view->show_hidden_files = g->initial_hidden;
    gtk_widget_remove_css_class (GTK_WIDGET (view->list_base), "qi-photos");
    if (!view->in_destruction) qi_sync_toolbar (gtk_widget_get_root (GTK_WIDGET (view)));
    gtk_overlay_remove_overlay (GTK_OVERLAY (view->overlay), g->bar);
    gtk_widget_set_margin_top (GTK_WIDGET (view->list_base), 0);
    g_object_set_data (G_OBJECT (view->list_base), "qi-size", NULL);
    g_object_notify (G_OBJECT (view->list_base), "icon-size");
    g_object_set_data (G_OBJECT (view), "qi-gallery", NULL);
    if (!view->in_destruction) {
        nautilus_files_view_update_status_overlay (view);
        qi_highlight (view);
    }
    update_zoom_actions_state (view);
    if (reload && !view->in_destruction && view->directory) load_directory (view, view->directory);
}

static gboolean
qi_is_media (NautilusFile *file)
{
    const char *mime = nautilus_file_get_mime_type (file);
    return mime && (g_str_has_prefix (mime, "image/") || g_str_has_prefix (mime, "video/"));
}

typedef struct { gint64 mtime, capture; char *path; GWeakRef file; } QiStamp;

static void
qi_stamp_free (gpointer data)
{
    QiStamp *stamp = data;
    g_weak_ref_clear (&stamp->file);
    g_free (stamp->path);
    g_free (stamp);
}

static gint64
qi_date (NautilusFile *file)
{
    gint64 *stamp = g_object_get_data (G_OBJECT (file), "qi-date");
    gint64 modified = nautilus_file_get_mtime (file);
    return stamp && stamp[0] == modified ? stamp[1] : modified;
}

static int
qi_period_key (NautilusFile *file, int group)
{
    g_autoptr(GDateTime) t = g_date_time_new_from_unix_local (qi_date (file));
    if (!t) return 0;
    int year = g_date_time_get_year (t);
    return group == 1 ? year : year * 100 + g_date_time_get_month (t);
}

#include "qi-library.inc"

static gboolean
qi_filter (gpointer item, gpointer data)
{
    QiGallery *g = data;
    NautilusFile *file = nautilus_view_item_get_file (item);
    if (g->section == QI_COLLECTIONS) return nautilus_file_is_directory (file);
    if (!qi_in_section (g, file)) return FALSE;
    if (g->section == QI_HIDDEN) return TRUE;
    if (!qi_is_media (file)) return FALSE;
    gboolean video = g_str_has_prefix (nautilus_file_get_mime_type (file), "video/");
    if ((g->kind == 1 && video) || (g->kind == 2 && !video)) return FALSE;
    return (!g->key || qi_period_key (file, g->group) == g->key);
}

static gint
qi_date_order (gconstpointer a, gconstpointer b, gpointer data)
{
    NautilusFile *first = nautilus_view_item_get_file ((NautilusViewItem *) a);
    NautilusFile *second = nautilus_view_item_get_file ((NautilusViewItem *) b);
    gint64 x = qi_date (first), y = qi_date (second);
    return (x < y) - (x > y);
}

static void qi_caption (NautilusFilesView *view);

static void
qi_selected_period (GtkDropDown *dropdown, GParamSpec *pspec, QiGallery *g)
{
    GtkStringObject *item = gtk_drop_down_get_selected_item (dropdown);
    if (!item) return;
    g->key = GPOINTER_TO_INT (g_object_get_data (G_OBJECT (item), "qi-key"));
    gtk_filter_changed (GTK_FILTER (g->media), GTK_FILTER_CHANGE_DIFFERENT);
    qi_caption (g->owner);
}

static gint
qi_descending (gconstpointer a, gconstpointer b)
{
    return GPOINTER_TO_INT (b) - GPOINTER_TO_INT (a);
}

static void
qi_periods (NautilusFilesView *view)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    if (!g || !view->directory) return;
    gtk_widget_set_visible (GTK_WIDGET (g->period), g->group != 0);
    int previous = g->key;
    g->key = 0;
    gtk_string_list_splice (g->labels, 0, g_list_model_get_n_items (G_LIST_MODEL (g->labels)), NULL);
    if (g->group) {
        g_autoptr(GHashTable) seen = g_hash_table_new (g_direct_hash, g_direct_equal);
        g_autolist(NautilusFile) files = nautilus_directory_get_file_list (view->directory);
        for (GList *l = files; l; l = l->next) {
            if (!qi_is_media (l->data)) continue;
            int key = qi_period_key (l->data, g->group);
            if (key) g_hash_table_add (seen, GINT_TO_POINTER (key));
        }
        g_autoptr(GList) keys = g_hash_table_get_keys (seen);
        keys = g_list_sort (keys, qi_descending);
        guint index = 0, selected = 0;
        for (GList *l = keys; l; l = l->next, index++) {
            int key = GPOINTER_TO_INT (l->data);
            g_autofree char *label = g->group == 1 ? g_strdup_printf ("%d", key)
                                                   : g_strdup_printf ("%02d/%d", key % 100, key / 100);
            gtk_string_list_append (g->labels, label);
            g_autoptr(GObject) item = g_list_model_get_item (G_LIST_MODEL (g->labels), index);
            g_object_set_data (item, "qi-key", l->data);
            if (key == previous) selected = index;
        }
        gtk_drop_down_set_selected (g->period, selected);
        qi_selected_period (g->period, NULL, g);
    }
    gtk_filter_changed (GTK_FILTER (g->media), GTK_FILTER_CHANGE_DIFFERENT);
}

/* A single bounded worker per gallery. Never touch GTK or Nautilus objects
 * off the main thread. Metadata lives only as long as the file object. */
static void
qi_read_dates (GTask *task, gpointer source, gpointer data, GCancellable *cancel)
{
    GPtrArray *files = data;
    for (guint i = 0; i < files->len; i++) {
        if (g_task_return_error_if_cancelled (task)) return;
        QiStamp *stamp = g_ptr_array_index (files, i);
        ExifData *exif = exif_data_new_from_file (stamp->path);
        if (!exif) continue;
        ExifEntry *entry = exif_data_get_entry (exif, EXIF_TAG_DATE_TIME_ORIGINAL);
        char text[64] = {0};
        int y, m, d, h, min, sec;
        if (entry && exif_entry_get_value (entry, text, sizeof text) &&
            sscanf (text, "%4d:%2d:%2d %2d:%2d:%2d", &y,&m,&d,&h,&min,&sec) == 6) {
            g_autoptr(GDateTime) time = g_date_time_new_local (y,m,d,h,min,sec);
            if (time) stamp->capture = g_date_time_to_unix (time);
        }
        exif_data_unref (exif);
    }
    g_task_return_boolean (task, TRUE);
}

static void
qi_caption (NautilusFilesView *view)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    if (!g || !g->subtitle) return;
    GListModel *model = G_LIST_MODEL (view->model);
    guint count = g_list_model_get_n_items (model);
    nautilus_files_view_update_status_overlay (view);
    if (!count && !view->loading)
        adw_status_page_set_title (ADW_STATUS_PAGE (view->empty_view_page),
            g->section == QI_COLLECTIONS ? qi_label ("No folders here", "Nenhuma pasta nesta localização", "No hay carpetas aquí") :
            qi_label ("No results", "Nenhum resultado encontrado", "Sin resultados"));
    gtk_widget_set_visible (g->subtitle, count > 0);
    if (g->section == QI_HIDDEN) {
        g_autofree char *summary = g_strdup_printf ("%u", count);
        gtk_label_set_text (GTK_LABEL (g->subtitle), summary);
        return;
    }
    if (g->section == QI_COLLECTIONS) {
        g_autofree char *summary = g_strdup_printf ("%u %s", count, count == 1 ?
            qi_label ("folder","pasta","carpeta") : qi_label ("folders","pastas","carpetas"));
        gtk_label_set_text (GTK_LABEL (g->subtitle), summary);
        return;
    }
    gtk_label_set_wrap (GTK_LABEL (g->title), count == 0);
    if (!count) {
        gtk_label_set_text (GTK_LABEL (g->subtitle), "");
        return;
    }
    g_autoptr(GtkTreeListRow) head = g_list_model_get_item (model, 0);
    g_autoptr(GtkTreeListRow) tail = g_list_model_get_item (model, count - 1);
    if (!head || !tail) return;
    g_autoptr(NautilusViewItem) first = gtk_tree_list_row_get_item (head);
    g_autoptr(NautilusViewItem) last = gtk_tree_list_row_get_item (tail);
    if (!first || !last) return;
    g_autoptr(GDateTime) start = g_date_time_new_from_unix_local (qi_date (nautilus_view_item_get_file (last)));
    g_autoptr(GDateTime) end = g_date_time_new_from_unix_local (qi_date (nautilus_view_item_get_file (first)));
    if (!start || !end) return;
    g_autofree char *from = g_date_time_format (start, "%d/%m/%y");
    g_autofree char *to = g_date_time_format (end, "%d/%m/%y");
    g_autofree char *span = g_str_equal (from, to) ? g_strdup (from) : g_strdup_printf ("%s – %s", from, to);
    gtk_label_set_text (GTK_LABEL (g->subtitle), span);
}

static void
qi_dates_ready (GObject *source, GAsyncResult *result, gpointer user_data)
{
    GTask *task = G_TASK (result);
    if (!g_task_propagate_boolean (task, NULL)) return;
    NautilusFilesView *view = NAUTILUS_FILES_VIEW (source);
    QiGallery *g = g_object_get_data (source, "qi-gallery");
    if (!g || g->cancel != g_task_get_cancellable (task)) return;
    GPtrArray *files = g_task_get_task_data (task);
    for (guint i = 0; i < files->len; i++) {
        QiStamp *s = g_ptr_array_index (files, i);
        g_autoptr(GObject) file = g_weak_ref_get (&s->file);
        if (!file) continue;
        gint64 *dates = g_new (gint64, 2);
        dates[0] = s->mtime;
        dates[1] = s->capture ? s->capture : s->mtime;
        g_object_set_data_full (file, "qi-date", dates, g_free);
    }
    nautilus_view_model_sort (view->model);
    qi_caption (view);
    if (g->group) qi_periods (view);
}

static void
qi_load_dates (NautilusFilesView *view)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    if (!g || !view->directory || view->loading) return;
    if (g->group) qi_periods (view);
    qi_caption (view);
    g_autoptr(GPtrArray) files = g_ptr_array_new_with_free_func (qi_stamp_free);
    g_autolist(NautilusFile) list = nautilus_directory_get_file_list (view->directory);
    for (GList *l = list; l; l = l->next) {
        NautilusFile *file = l->data;
        if (g_strcmp0 (nautilus_file_get_mime_type (file), "image/jpeg")) continue;
        gint64 *cached = g_object_get_data (G_OBJECT (file), "qi-date");
        if (cached && cached[0] == nautilus_file_get_mtime (file)) continue;
        g_autoptr(GFile) location = nautilus_file_get_location (file);
        g_autofree char *path = g_file_get_path (location);
        if (!path) continue;
        QiStamp *s = g_new0 (QiStamp, 1);
        s->path = g_steal_pointer (&path);
        s->mtime = nautilus_file_get_mtime (file);
        g_weak_ref_init (&s->file, file);
        g_ptr_array_add (files, s);
    }
    g_cancellable_cancel (g->cancel);
    g_clear_object (&g->cancel);
    g->cancel = g_cancellable_new ();
    if (!files->len) return;
    g_autoptr(GTask) task = g_task_new (view, g->cancel, qi_dates_ready, NULL);
    g_task_set_task_data (task, g_steal_pointer (&files), (GDestroyNotify) g_ptr_array_unref);
    g_task_run_in_thread (task, qi_read_dates);
}

static void
qi_group_changed (GtkToggleButton *button, NautilusFilesView *view)
{
    if (!gtk_toggle_button_get_active (button)) return;
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    g->group = GPOINTER_TO_INT (g_object_get_data (G_OBJECT (button), "qi-group"));
    qi_periods (view);
    qi_caption (view);
}

enum { QI_MIN = 64, QI_DEFAULT = 184, QI_MAX = 256 };

static void
qi_zoom_state (NautilusFilesView *view)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    if (!g->scale) return;
    int size = gtk_range_get_value (g->scale);
    const char *names[] = { "zoom-in", "zoom-out", "zoom-standard" };
    gboolean enabled[] = { size < QI_MAX, size > QI_MIN, size != QI_DEFAULT };
    for (guint i = 0; i < G_N_ELEMENTS (names); ++i) {
        GAction *a = g_action_map_lookup_action (G_ACTION_MAP (view->view_action_group), names[i]);
        g_simple_action_set_enabled (G_SIMPLE_ACTION (a), enabled[i]);
    }
}

static gboolean
qi_zoom_action (NautilusFilesView *view, int delta)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    if (!g || !g->scale) return FALSE;
    gtk_range_set_value (g->scale, delta ? gtk_range_get_value (g->scale) + delta : QI_DEFAULT);
    return TRUE;
}

static void
qi_zoom (GtkRange *range, NautilusFilesView *view)
{
    guint size = gtk_range_get_value (range);
    qi_zoom_state (view);
    g_object_set_data (G_OBJECT (view->list_base), "qi-size", GUINT_TO_POINTER (size));
    g_object_notify (G_OBJECT (view->list_base), "icon-size");
}

static void
qi_filter_kind (GtkDropDown *button, GParamSpec *spec, QiGallery *g)
{
    g->kind = gtk_drop_down_get_selected (button);
    gtk_filter_changed (GTK_FILTER (g->media), GTK_FILTER_CHANGE_DIFFERENT);
    qi_caption (g->owner);
}

static void
qi_selection_tools (NautilusFilesView *view)
{
    QiGallery *g = g_object_get_data (G_OBJECT (view), "qi-gallery");
    /* Model changes may signal selection before the toolbar exists. */
    if (!g || !g->bar) return;
    GtkWidget *rotate = g_object_get_data (G_OBJECT (g->bar), "rotate");
    GtkWidget *heart = g_object_get_data (G_OBJECT (g->bar), "heart");
    if (!rotate || !heart) return;
    g_autolist(NautilusFile) files = nautilus_files_view_get_selection (view);
    const char *mime = files && !files->next ? nautilus_file_get_mime_type (files->data) : NULL;
    g_autofree char *path = qi_selected_path (view);
    gtk_widget_set_sensitive (rotate, path && mime && (!strcmp (mime, "image/jpeg") ||
        !strcmp (mime, "image/png") || !strcmp (mime, "image/webp")));
    gboolean starred = g_action_group_get_action_enabled (G_ACTION_GROUP (view->view_action_group), "unstar");
    gtk_actionable_set_action_name (GTK_ACTIONABLE (heart), starred ? "view.unstar" : "view.star");
    gtk_widget_set_tooltip_text (heart, starred ? _("Unstar") : _("Star"));
}

static void
qi_mode (GSimpleAction *action, GVariant *parameter, gpointer data)
{
    NautilusFilesView *view = data;

    const char *mode = g_variant_get_string (parameter, NULL);
    guint id = g_str_equal (mode, "list") ? NAUTILUS_VIEW_LIST_ID : NAUTILUS_VIEW_GRID_ID;
    qi_leave_gallery (view);
    if (nautilus_files_view_get_view_id (view) != id)
        gtk_widget_activate_action (GTK_WIDGET (view), "slot.files-view-mode", "u", id);
    if (!g_str_equal (mode, "gallery") || nautilus_files_view_get_view_id (view) != NAUTILUS_VIEW_GRID_ID) {
        qi_sync_toolbar (gtk_widget_get_root (GTK_WIDGET (view)));
        return;
    }
    QiGallery *g = g_new0 (QiGallery, 1);
    g->cancel = g_cancellable_new ();
    g->duplicates = g_hash_table_new_full (g_direct_hash, g_direct_equal, g_object_unref, NULL);
    g->initial_hidden = view->show_hidden_files;
    g_object_set_data_full (G_OBJECT (view), "qi-gallery", g, qi_free_gallery);
    g_set_object (&g->base, nautilus_view_model_get_filter (view->model));
    g_set_object (&g->order, nautilus_view_model_get_sorter (view->model));
    g->media = gtk_custom_filter_new (qi_filter, g, NULL);
    g_autoptr(GtkEveryFilter) all = gtk_every_filter_new ();
    if (g->base) gtk_multi_filter_append (GTK_MULTI_FILTER (all), g_object_ref (g->base));
    gtk_multi_filter_append (GTK_MULTI_FILTER (all), GTK_FILTER (g_object_ref (g->media)));
    nautilus_view_model_set_filter (view->model, GTK_FILTER (all));
    g_autoptr(GtkCustomSorter) sorter = gtk_custom_sorter_new (qi_date_order, NULL, NULL);
    g_set_object (&g->dates, GTK_SORTER (sorter));
    nautilus_view_model_set_sorter (view->model, g->dates);
    g->owner = view;
    g->bar = adw_breakpoint_bin_new ();
    gtk_widget_set_size_request (g->bar, 1, 52);
    GtkWidget *handle = gtk_window_handle_new ();
    GtkWidget *scroller = gtk_scrolled_window_new ();
    gtk_scrolled_window_set_policy (GTK_SCROLLED_WINDOW (scroller), GTK_POLICY_AUTOMATIC, GTK_POLICY_NEVER);
    gtk_scrolled_window_set_child (GTK_SCROLLED_WINDOW (scroller), handle);
    adw_breakpoint_bin_set_child (ADW_BREAKPOINT_BIN (g->bar), scroller);
    GtkWidget *row = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 12);
    gtk_widget_add_css_class (row, "qi-gallery-row");
    gtk_window_handle_set_child (GTK_WINDOW_HANDLE (handle), row);
    g_autoptr(GdkPaintable) scene = gtk_widget_paintable_new (GTK_WIDGET (view->list_base));
    gtk_widget_set_valign (g->bar, GTK_ALIGN_START);
    GtkWidget *heading = gtk_box_new (GTK_ORIENTATION_VERTICAL, 1);
    gtk_widget_set_hexpand (heading, TRUE);
    gtk_widget_set_valign (heading, GTK_ALIGN_CENTER);
    gtk_widget_set_can_target (heading, FALSE);
    gtk_widget_add_css_class (heading, "qi-caption");
    gtk_widget_set_size_request (heading, 74, -1);
    GtkWidget *title = gtk_label_new (qi_label ("Photo Library", "Fototeca", "Fototeca"));
    g->title = title;
    gtk_label_set_xalign (GTK_LABEL (title), 0);
    gtk_label_set_ellipsize (GTK_LABEL (title), PANGO_ELLIPSIZE_END);
    gtk_label_set_max_width_chars (GTK_LABEL (title), 26);
    gtk_label_set_lines (GTK_LABEL (title), 2);
    gtk_label_set_wrap (GTK_LABEL (title), TRUE);
    gtk_label_set_wrap_mode (GTK_LABEL (title), PANGO_WRAP_WORD_CHAR);
    gtk_widget_add_css_class (title, "heading");
    g->subtitle = gtk_label_new (NULL);
    gtk_label_set_xalign (GTK_LABEL (g->subtitle), 0);
    gtk_widget_add_css_class (g->subtitle, "dim-label");
    gtk_widget_add_css_class (g->subtitle, "caption");
    gtk_box_append (GTK_BOX (heading), title);
    gtk_box_append (GTK_BOX (heading), g->subtitle);
    gtk_label_set_ellipsize (GTK_LABEL (g->subtitle), PANGO_ELLIPSIZE_END);
    GtkWidget *history = g_object_new (NAUTILUS_TYPE_HISTORY_CONTROLS,
                                       "window-slot", view->slot, "valign", GTK_ALIGN_CENTER, NULL);
    GtkWidget *restore = gtk_box_new (GTK_ORIENTATION_HORIZONTAL, 8);
    GtkWidget *controls = gtk_window_controls_new (GTK_PACK_START);
    gtk_box_append (GTK_BOX (restore), controls);
    GtkWidget *reopen = qi_tool (restore, "view_sidebar", _("Toggle Sidebar"), "win.toggle-sidebar");
    gtk_widget_add_css_class (reopen, "qi-sidebar-toggle");
    gtk_widget_set_valign (restore, GTK_ALIGN_CENTER);
    gtk_box_append (GTK_BOX (row), restore);
    GtkWidget *split = gtk_widget_get_ancestor (GTK_WIDGET (view), ADW_TYPE_OVERLAY_SPLIT_VIEW);
    if (split)
        g_object_bind_property (split, "show-sidebar", restore, "visible",
                                G_BINDING_SYNC_CREATE | G_BINDING_INVERT_BOOLEAN);
    else gtk_widget_set_visible (restore, FALSE);
    gtk_box_append (GTK_BOX (row), history);
    gtk_box_append (GTK_BOX (row), heading);
    AdwBreakpoint *compact = adw_breakpoint_new (adw_breakpoint_condition_parse ("max-width: 1080px"));
    const char *classes[] = { "qi-gallery-row", "qi-compact", NULL };
    adw_breakpoint_add_setters (compact, G_OBJECT (row), "spacing", 4, G_OBJECT (row), "css-classes", classes, NULL);
    adw_breakpoint_bin_add_breakpoint (ADW_BREAKPOINT_BIN (g->bar), compact);
    GtkWidget *zoom = qi_lens (row, scene);
    qi_tool (zoom, "minus", _("Zoom Out"), "view.zoom-out");
    qi_tool (zoom, "plus", _("Zoom In"), "view.zoom-in");
    g->strip = qi_lens (row, scene);
    gtk_widget_add_css_class (g->strip, "qi-periods");
    const char *labels[] = {qi_label ("All Photos","Todas as Fotos","Todas las fotos"),
                            qi_label ("Years","Anos","Años"), qi_label ("Months","Meses","Meses")};
    GtkWidget *choices = gtk_box_new (GTK_ORIENTATION_VERTICAL, 4);
    gtk_widget_set_visible (choices, FALSE);
    GtkCheckButton *choice_group = NULL;
    GtkToggleButton *first = NULL;
    for (int i = 1; i <= 3; i++) {
        GtkWidget *button = gtk_toggle_button_new_with_label (labels[i%3]);
        if (!first) first = GTK_TOGGLE_BUTTON (button);
        else gtk_toggle_button_set_group (GTK_TOGGLE_BUTTON (button), first);
        g_object_set_data (G_OBJECT (button), "qi-group", GINT_TO_POINTER (i%3));
        gtk_box_append (GTK_BOX (g->strip), button);
        if (i == 3) gtk_toggle_button_set_active (GTK_TOGGLE_BUTTON (button), TRUE);
        GtkWidget *choice = gtk_check_button_new_with_label (labels[i%3]);
        if (!choice_group) choice_group = GTK_CHECK_BUTTON (choice);
        else gtk_check_button_set_group (GTK_CHECK_BUTTON (choice), choice_group);
        gtk_box_append (GTK_BOX (choices), choice);
        g_object_bind_property (button, "active", choice, "active",
                                G_BINDING_BIDIRECTIONAL | G_BINDING_SYNC_CREATE);
        g_signal_connect_object (button, "toggled", G_CALLBACK (qi_group_changed), view, 0);
    }
    g->labels = gtk_string_list_new (NULL);
    g->period = GTK_DROP_DOWN (gtk_drop_down_new (G_LIST_MODEL (g->labels), NULL));
    gtk_widget_set_visible (GTK_WIDGET (g->period), FALSE);
    GtkWidget *organize = qi_lens (row, scene);
    qi_tool (organize, "focus", _("Reset Zoom"), "view.zoom-standard");
    GtkWidget *filter = qi_menu (organize, "filter-2", _("Filter"));
    GtkWidget *popup = gtk_popover_new ();
    GtkWidget *options = gtk_box_new (GTK_ORIENTATION_VERTICAL, 8);
    gtk_box_append (GTK_BOX (options), choices);
    AdwBreakpoint *small = adw_breakpoint_new (adw_breakpoint_condition_parse ("max-width: 680px"));
    adw_breakpoint_add_setters (small, G_OBJECT (row), "spacing", 4, G_OBJECT (row), "css-classes", classes,
                                G_OBJECT (g->strip), "visible", FALSE,
                                G_OBJECT (choices), "visible", TRUE, NULL);
    adw_breakpoint_bin_add_breakpoint (ADW_BREAKPOINT_BIN (g->bar), small);
    gtk_widget_set_size_request (options, 174, -1);
    const char *types[] = {qi_label ("All Media","Todas as mídias","Todos los medios"),
                           qi_label ("Photos","Fotos","Fotos"), qi_label ("Videos","Vídeos","Vídeos"), NULL};
    GtkWidget *picker = gtk_drop_down_new_from_strings (types);
    g->picker = GTK_DROP_DOWN (picker);
    gtk_box_append (GTK_BOX (options), picker);
    g_signal_connect (picker, "notify::selected", G_CALLBACK (qi_filter_kind), g);
    gtk_box_append (GTK_BOX (options), GTK_WIDGET (g->period));
    gtk_popover_set_child (GTK_POPOVER (popup), options);
    gtk_menu_button_set_popover (GTK_MENU_BUTTON (filter), popup);
    GtkWidget *more = qi_menu (organize, "dots", _("More Options"));
    g_autoptr(GMenu) menu = g_menu_new ();
    g_menu_append (menu, _("Grid View"), "view.qi-mode::grid");
    g_menu_append (menu, _("List View"), "view.qi-mode::list");
    g_menu_append (menu, _("Preview"), "view.preview-selection");
    g_menu_append (menu, _("Go Up"), "slot.up");
    g_menu_append (menu, _("Toggle Sidebar"), "win.toggle-sidebar");
    gtk_menu_button_set_menu_model (GTK_MENU_BUTTON (more), G_MENU_MODEL (menu));
    GtkWidget *actions = qi_lens (row, scene);
    qi_tool (actions, "info", _("Properties"), "view.properties");
    qi_tool (actions, "upload", _("Share via Email"), "view.send-email");
    GtkWidget *heart = qi_tool (actions, "heart", _("Star"), "view.star");
    GtkWidget *rotate = qi_tool (actions, "rotate-2",
        qi_label ("Rotate a copy left", "Girar uma cópia à esquerda", "Girar una copia a la izquierda"),
        "view.qi-file::rotate-left");
    g_object_set_data (G_OBJECT (g->bar), "rotate", rotate);
    g_object_set_data (G_OBJECT (g->bar), "heart", heart);
    GtkWidget *search_lens = qi_lens (row, scene);
    gtk_widget_add_css_class (search_lens, "qi-search-lens");
    qi_tool (search_lens, "search", _("Search"), "slot.search-visible");
    g_signal_connect (g->period, "notify::selected-item", G_CALLBACK (qi_selected_period), g);
    GtkWidget *scale = gtk_scale_new_with_range (GTK_ORIENTATION_HORIZONTAL, QI_MIN, QI_MAX, 1);
    g->scale = GTK_RANGE (scale);
    gtk_widget_set_size_request (scale, 96, -1);
    gtk_widget_set_tooltip_text (scale, _("Zoom"));
    gtk_range_set_value (GTK_RANGE (scale), QI_DEFAULT);
    gtk_box_append (GTK_BOX (options), scale);
    g_signal_connect_object (scale, "value-changed", G_CALLBACK (qi_zoom), view, 0);
    qi_zoom (GTK_RANGE (scale), view);
    g_object_set_data (G_OBJECT (g->bar), "photo-tools", actions);
    g_object_set_data (G_OBJECT (g->bar), "photo-filter", filter);
    gtk_widget_set_margin_top (GTK_WIDGET (view->list_base), 52);
    gtk_widget_add_css_class (GTK_WIDGET (view->list_base), "qi-photos");
    gtk_overlay_add_overlay (GTK_OVERLAY (view->overlay), g->bar);

    g_object_set_data (G_OBJECT (view), "qi-bar", g->bar);
    qi_sync_toolbar (gtk_widget_get_root (GTK_WIDGET (view)));
    qi_selection_tools (view);
    qi_highlight (view);
    qi_load_dates (view);
}

static void
qi_gallery_changed (NautilusFilesView *view)
{
    if (!view->in_destruction && !view->loading && g_object_get_data (G_OBJECT (view), "qi-gallery"))
        qi_caption (view);
}

static void
qi_loaded (NautilusFilesView *view)
{
    if (view->in_destruction || nautilus_window_slot_get_mode (view->slot) != NAUTILUS_MODE_BROWSE) return;
    if (!g_object_get_data (G_OBJECT (view), "qi-library")) {
        g_object_set_data_full (G_OBJECT (view), "qi-library", g_object_ref_sink (qi_library (view)), g_object_unref);
        g_signal_connect_object (view->model, "items-changed", G_CALLBACK (qi_gallery_changed), view, G_CONNECT_SWAPPED);
    }
    qi_sync_toolbar (gtk_widget_get_root (GTK_WIDGET (view)));
    qi_highlight (view);
    qi_load_dates (view);
}
