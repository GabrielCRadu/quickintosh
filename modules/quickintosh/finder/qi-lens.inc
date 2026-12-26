/* Sample only the content, never an image of the entire window. The paintable
 * shares GTK's render nodes and invalidates on scrolling or thumbnail updates.
 * Each capsule gets its own clip, so neighbouring photos tint it independently. */
#include "qi-picture.h"

typedef struct {
    GtkBox parent;
    GdkPaintable *scene;
} QiLens;
typedef GtkBoxClass QiLensClass;
static GType qi_lens_get_type (void);
G_DEFINE_TYPE (QiLens, qi_lens, GTK_TYPE_BOX)

static void
qi_lens_snapshot (GtkWidget *widget, GtkSnapshot *snapshot)
{
    QiLens *lens = (QiLens *) widget;
    GtkWidget *grid = lens->scene ? gtk_widget_paintable_get_widget (GTK_WIDGET_PAINTABLE (lens->scene)) : NULL;
    int w = gtk_widget_get_width (widget), h = gtk_widget_get_height (widget);
    graphene_rect_t rect = GRAPHENE_RECT_INIT (0, 0, w, h);
    GskRoundedRect outline;
    gsk_rounded_rect_init_from_rect (&outline, &rect, h / 2.f);
    gtk_snapshot_push_rounded_clip (snapshot, &outline);
    AdwStyleManager *style = adw_style_manager_get_default ();
    graphene_point_t offset;
    gboolean glass = lens->scene && grid && !adw_style_manager_get_high_contrast (style)
        && !g_object_get_data (G_OBJECT (gtk_widget_get_display (widget)), "qi-solid-gallery")
        && gtk_widget_compute_point (grid, widget, &GRAPHENE_POINT_INIT (0, 0), &offset);
    if (glass) {
        gtk_snapshot_push_blur (snapshot, 10);
        gtk_snapshot_save (snapshot);
        gtk_snapshot_translate (snapshot, &offset);
        gdk_paintable_snapshot (lens->scene, snapshot, gtk_widget_get_width (grid), gtk_widget_get_height (grid));
        gtk_snapshot_restore (snapshot);
        gtk_snapshot_pop (snapshot);
    }
    GdkRGBA ink;
    gtk_widget_get_color (widget, &ink);
    gboolean dark = ink.red + ink.green + ink.blue > 1.5;
    GdkRGBA tint = dark ? (GdkRGBA){.071,.071,.078,.71} : (GdkRGBA){.98,.98,1,.77};
    if (!glass) tint.alpha = 1;
    gtk_snapshot_append_color (snapshot, &tint, &rect);
    gtk_snapshot_pop (snapshot);
    const float widths[4] = {1,1,1,1};
    ink.alpha = .12;
    const GdkRGBA colors[4] = {ink, ink, ink, ink};
    gtk_snapshot_append_border (snapshot, &outline, widths, colors);
    GTK_WIDGET_CLASS (qi_lens_parent_class)->snapshot (widget, snapshot);
}

static void
qi_lens_dispose (GObject *object)
{
    g_clear_object (&((QiLens *) object)->scene);
    G_OBJECT_CLASS (qi_lens_parent_class)->dispose (object);
}

static void
qi_lens_class_init (QiLensClass *klass)
{
    GTK_WIDGET_CLASS (klass)->snapshot = qi_lens_snapshot;
    G_OBJECT_CLASS (klass)->dispose = qi_lens_dispose;
}

static void
qi_lens_init (QiLens *lens)
{
    gtk_widget_add_css_class (GTK_WIDGET (lens), "qi-lens");
    gtk_widget_set_valign (GTK_WIDGET (lens), GTK_ALIGN_CENTER);
}

GtkWidget *
qi_lens (GtkWidget *row, GdkPaintable *scene)
{
    QiLens *lens = g_object_new (qi_lens_get_type (), NULL);
    if (scene) {
        lens->scene = g_object_ref (scene);
        g_signal_connect_object (scene, "invalidate-contents", G_CALLBACK (gtk_widget_queue_draw), lens, G_CONNECT_SWAPPED);
    }
    if (row) gtk_box_append (GTK_BOX (row), GTK_WIDGET (lens));
    return GTK_WIDGET (lens);
}

static GtkWidget *
qi_tool (GtkWidget *box, const char *png, const char *tip, const char *action)
{
    GtkWidget *button = gtk_button_new ();
    gtk_button_set_child (GTK_BUTTON (button), qi_picture (png, 18));
    gtk_widget_set_tooltip_text (button, tip);
    gtk_widget_set_focus_on_click (button, FALSE);
    if (action) gtk_actionable_set_detailed_action_name (GTK_ACTIONABLE (button), action);
    gtk_box_append (GTK_BOX (box), button);
    return button;
}

static GtkWidget *
qi_menu (GtkWidget *box, const char *png, const char *label)
{
    GtkWidget *button = gtk_menu_button_new ();
    gtk_menu_button_set_child (GTK_MENU_BUTTON (button), qi_picture (png, 18));
    gtk_widget_set_tooltip_text (button, label);
    gtk_box_append (GTK_BOX (box), button);
    return button;
}
