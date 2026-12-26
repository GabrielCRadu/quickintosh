#pragma once
#include <gtk/gtk.h>
static inline GtkWidget *
qi_picture (const char *name, int pixels)
{
    g_autofree char *file = g_strconcat (QI_PNG "/", name, ".png", NULL);
    GtkWidget *image = gtk_image_new_from_file (file);
    gtk_image_set_pixel_size (GTK_IMAGE (image), pixels);
    gtk_widget_add_css_class (image, "qi-picture");
    return image;
}

GtkWidget *qi_lens (GtkWidget *row, GdkPaintable *scene);
void qi_track_scroll (GtkScrolledWindow *scroll);
