/* Run in a private GTK display. Exercise the same controller as Finder and Bazaar. */
#include <adwaita.h>
#include "../../modules/quickintosh/sidebar-peek.h"

static void
settle (int ms)
{
    gint64 end = g_get_monotonic_time () + ms * 1000;
    while (g_get_monotonic_time () < end) {
        g_main_context_iteration (NULL, FALSE);
        g_usleep (1000);
    }
}

static void
exercise (gboolean compact)
{
    GtkWindow *window = GTK_WINDOW (gtk_window_new ());
    AdwOverlaySplitView *split = ADW_OVERLAY_SPLIT_VIEW (adw_overlay_split_view_new ());
    gtk_window_set_default_size (window, 720, 460);
    gtk_window_set_child (window, GTK_WIDGET (split));
    adw_overlay_split_view_set_sidebar (split, gtk_label_new ("Sidebar"));
    adw_overlay_split_view_set_content (split, gtk_label_new ("Content"));
    adw_overlay_split_view_set_collapsed (split, compact);
    adw_overlay_split_view_set_show_sidebar (split, FALSE);
    qi_sidebar_peek (split);
    g_autoptr(GListModel) controllers = gtk_widget_observe_controllers (GTK_WIDGET (split));
    g_autoptr(GtkEventController) motion = g_list_model_get_item (controllers, 0);
    g_assert_true (GTK_IS_EVENT_CONTROLLER_MOTION (motion));
    gtk_window_present (window);
    settle (450);
    g_signal_emit_by_name (motion, "motion", 6., 120.);
    g_signal_emit_by_name (motion, "motion", 450., 120.);
    settle (260);
    g_assert_false (adw_overlay_split_view_get_show_sidebar (split));
    g_signal_emit_by_name (motion, "motion", 6., 120.);
    settle (600);
    g_assert_true (adw_overlay_split_view_get_show_sidebar (split));
    g_signal_emit_by_name (motion, "motion", 100., 120.);
    settle (400);
    g_assert_true (adw_overlay_split_view_get_show_sidebar (split));
    g_signal_emit_by_name (motion, "leave");
    settle (400);
    g_assert_false (adw_overlay_split_view_get_show_sidebar (split));
    adw_overlay_split_view_set_show_sidebar (split, TRUE);
    g_signal_emit_by_name (motion, "leave");
    settle (400);
    g_assert_true (adw_overlay_split_view_get_show_sidebar (split));
    gtk_window_destroy (window);
}

int main (void)
{
    adw_init ();
    exercise (FALSE);
    exercise (TRUE);
    return 0;
}
