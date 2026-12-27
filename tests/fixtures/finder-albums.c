#include <gtk/gtk.h>
#include <glib/gstdio.h>
#define qi_label(en,pt,es) (en)
#include "qi-album-store.inc"

int main (int argc, char **argv)
{
    qi_album_init ();
    GListModel *model = G_LIST_MODEL (qi_albums);
    if (argc > 1) {
        g_assert_cmpuint (g_list_model_get_n_items (model), ==, 0);
        g_assert_cmpint (qi_album_invalid, ==, !strcmp (argv[1], "bad"));
        g_autoptr(GtkStringObject) pending = qi_album_new ("file:///pending", "Pending");
        if (!qi_album_invalid) {
            /* Another writer replaced our configuration after startup. */
            g_usleep (20000);
            g_assert_true (g_file_replace_contents (qi_album_file, "[]", 2, NULL, FALSE,
                                                   G_FILE_CREATE_PRIVATE, NULL, NULL, NULL));
        }
        g_assert_nonnull (qi_album_edit (NULL, pending, 0));
        g_assert_cmpuint (g_list_model_get_n_items (model), ==, 0);
        return 0;
    }
    g_assert_cmpuint (g_list_model_get_n_items (model), ==, 7);
    g_autoptr(GtkStringObject) first = g_list_model_get_item (model, 0);
    g_assert_cmpstr (gtk_string_object_get_string (first), ==, "Modelos");
    g_assert_nonnull (qi_album_edit (NULL, first, 0));
    g_autoptr(GtkStringObject) clash = qi_album_new ("file:///another", "MÚSICAS");
    g_assert_nonnull (qi_album_edit (NULL, clash, 0));
    g_autoptr(GtkStringObject) blank = qi_album_new ("file:///another", "  ");
    g_assert_nonnull (qi_album_edit (NULL, blank, 0));
    g_autoptr(GtkStringObject) added = qi_album_new ("file:///another", "Album");
    g_assert_null (qi_album_edit (NULL, added, G_MAXUINT));
    g_autoptr(GtkStringObject) changed = qi_album_new (qi_album_uri (first), "Renomeado");
    g_assert_null (qi_album_edit (first, changed, 0));
    g_assert_nonnull (qi_album_edit (first, NULL, 0));
    g_assert_null (qi_album_edit (changed, changed, 3));
    g_autoptr(GtkStringObject) moved = g_list_model_get_item (model, 3);
    g_assert_true (moved == changed);
    g_assert_null (qi_album_edit (changed, NULL, 3));
    g_assert_null (qi_album_edit (NULL, changed, 3));
    while (g_list_model_get_n_items (model)) {
        g_autoptr(GtkStringObject) item = g_list_model_get_item (model, 0);
        g_assert_null (qi_album_edit (item, NULL, 0));
    }
    return 0;
}
