#include "sidebar-peek.h"
// SPDX-License-Identifier: GPL-3.0-or-later
// Included in bz-window.c. Keep transactions, filters, details and the search
// engine owned by Bazaar. Only the navigation and editorial layout live here.
#include "bz-flathub-category.h"
#include "bz-flathub-state.h"
#include "bz-async-texture.h"
#include "qi-focus.inc"

typedef struct {
  const char *icon, *category, *en, *pt, *es;
} QiRoute;

enum { DISCOVER, ARCADE, CREATE, WORK, PLAY, DEVELOP, CATEGORIES, UPDATES, LIBRARY };
static const QiRoute routes[] = {
  {"discover", "trending", "Discover", "Descubra", "Descubrir"},
  {"arcade", "arcade", "Arcade", "Arcade", "Arcade"},
  {"create", "graphics", "Create", "Crie", "Crear"},
  {"work", "office", "Work", "Trabalhe", "Trabajar"},
  {"play", "game", "Play", "Jogue", "Jugar"},
  {"develop", "development", "Develop", "Desenvolva", "Desarrollar"},
  {"categories", NULL, "Categories", "Categorias", "Categorías"},
  {"updates", NULL, "Updates", "Atualizações", "Actualizaciones"},
  {NULL, NULL, "Library", "Biblioteca", "Biblioteca"},
  {"music", "audiovideo", "Audio & Video", "Áudio e vídeo", "Audio y vídeo"},
  {"education", "education", "Education", "Educação", "Educación"},
  {"network", "network", "Networking", "Redes", "Redes"},
  {"science", "science", "Science", "Ciência", "Ciencia"},
  {"system", "system", "System", "Sistema", "Sistema"},
  {"utility", "utility", "Utilities", "Utilitários", "Utilidades"},
  {"discover", "popular", "Popular Apps", "Apps populares", "Apps populares"},
  {"updates", "recently-updated", "Recently Updated", "Atualizados recentemente", "Actualizados recientemente"},
  {"categories", "recently-added", "New Apps", "Novos apps", "Apps nuevas"}
};

static const char *
qi_local (const char *en, const char *pt, const char *es)
{
  const char *lang = g_get_language_names ()[0];
  return g_str_has_prefix (lang, "pt") ? pt : g_str_has_prefix (lang, "es") ? es : en;
}

static const char *
qi_title (guint i)
{
  return qi_local (routes[i].en, routes[i].pt, routes[i].es);
}

static GtkWidget *
qi_add (GtkWidget *box, GtkWidget *widget, const char *style)
{
  if (style) gtk_widget_add_css_class (widget, style);
  if (box) gtk_box_append (GTK_BOX (box), widget);
  return widget;
}

static GtkWidget *
qi_text (GtkWidget *box, const char *text, const char *style)
{
  GtkWidget *label = qi_add (box, gtk_label_new (text), style);
  gtk_label_set_xalign (GTK_LABEL (label), 0);
  gtk_label_set_ellipsize (GTK_LABEL (label), PANGO_ELLIPSIZE_END);
  gtk_widget_set_hexpand (label, TRUE);
  return label;
}

static GtkWidget *
qi_box (GtkWidget *parent, gboolean vertical, int spacing, const char *style)
{
  return qi_add (parent, gtk_box_new (vertical ? GTK_ORIENTATION_VERTICAL :
                                     GTK_ORIENTATION_HORIZONTAL, spacing), style);
}

static GtkWidget *
qi_icon (const char *name, int pixels)
{
  g_autofree char *path = g_strdup_printf ("@QI_ART@/%s.png", name);
  GtkWidget *icon = gtk_image_new_from_file (path);
  gtk_image_set_pixel_size (GTK_IMAGE (icon), pixels);
  return icon;
}

static void qi_render (BzWindow *self);
static void qi_sync (BzWindow *self);
static void qi_select (BzWindow *self, guint index);

static void
qi_navigate (GtkButton *btn, BzWindow *self)
{
  gboolean entire = g_object_get_data (G_OBJECT (btn), "entire") != NULL;
  qi_select (self, GPOINTER_TO_UINT (g_object_get_data (G_OBJECT (btn), "route")));
  if (self->qi_route == DISCOVER && entire) { self->qi_limit = 24; qi_sync (self); qi_render (self); }
}

static GtkWidget *
qi_link (BzWindow *self, guint index, GtkWidget *parent, const char *style)
{
  GtkWidget *btn = qi_add (parent, gtk_button_new (), style);
  gtk_widget_add_css_class (btn, "flat");
  g_object_set_data (G_OBJECT (btn), "route", GUINT_TO_POINTER (index));
  g_signal_connect_object (btn, "clicked", G_CALLBACK (qi_navigate), self, 0);
  return btn;
}

// Follow ProfileState's local account picture and its system fallbacks.
static char *
qi_avatar_path (JsonObject *profile)
{
  const char *path = profile ? json_object_get_string_member_with_default (profile, "avatar", "") : "";
  const char *home = g_get_home_dir ();
  if (g_str_has_prefix (path, "file://")) return g_filename_from_uri (path, NULL, NULL);
  if (g_str_has_prefix (path, "~/")) return g_build_filename (home, path + 2, NULL);
  if (g_path_is_absolute (path)) return g_strdup (path);
  if (profile && json_object_get_boolean_member_with_default (profile, "hideSystemAvatar", FALSE))
    return NULL;
  const char *names[] = { ".face", ".face.icon" };
  for (guint i = 0; i < G_N_ELEMENTS (names); i++)
    {
      g_autofree char *file = g_build_filename (home, names[i], NULL);
      if (g_file_test (file, G_FILE_TEST_IS_REGULAR)) return g_steal_pointer (&file);
    }
  return g_build_filename ("/var/lib/AccountsService/icons", g_get_user_name (), NULL);
}

static void
qi_avatar_loaded (BzAsyncTexture *photo, GParamSpec *spec, AdwAvatar *avatar)
{
  // A previous request can finish after the picture was changed or removed.
  if (photo != g_object_get_data (G_OBJECT (avatar), "qi-photo")) return;
  g_autoptr(GdkTexture) image = bz_async_texture_dup_texture (photo);
  adw_avatar_set_custom_image (avatar, GDK_PAINTABLE (image));
}

static void
qi_avatar_reload (AdwAvatar *avatar)
{
  GFile *file = g_object_get_data (G_OBJECT (avatar), "qi-avatar-file");
  if (file) g_object_set_data (G_OBJECT (file), "qi-profile-photo", GINT_TO_POINTER (1));
  BzAsyncTexture *photo = file && g_file_query_file_type (file, G_FILE_QUERY_INFO_NONE, NULL) == G_FILE_TYPE_REGULAR
    ? bz_async_texture_new (file, NULL) : NULL;
  adw_avatar_set_custom_image (avatar, NULL);
  g_object_set_data_full (G_OBJECT (avatar), "qi-photo", photo, g_object_unref);
  if (photo)
    {
      g_signal_connect_object (photo, "notify::loaded", G_CALLBACK (qi_avatar_loaded), avatar, 0);
      if (bz_async_texture_get_loaded (photo)) qi_avatar_loaded (photo, NULL, avatar);
    }
}

static void
qi_avatar_sync (AdwAvatar *avatar)
{
  g_autoptr(JsonParser) parser = json_parser_new ();
  JsonObject *settings = qi_read (parser, "core/settings-preferences.json");
  JsonObject *profile = qi_child (settings, "profile");
  g_autofree char *custom = g_strdup (profile ? json_object_get_string_member_with_default (profile, "displayName", "") : "");
  const char *name = g_strstrip (custom);
  if (!*name)
    {
      name = g_get_real_name ();
      if (!name || !*name || g_str_equal (name, "Unknown")) name = g_get_user_name ();
    }
  if (!name || !*name) name = "?";
  GtkLabel *label = GTK_LABEL (gtk_widget_get_next_sibling (GTK_WIDGET (avatar)));
  gtk_label_set_text (label, name);
  // Pass a single normalized initial to Adwaita, even for multipart names.
  g_autofree char *normalized = g_utf8_normalize (name, -1, G_NORMALIZE_DEFAULT_COMPOSE);
  char initial[7] = {0};
  g_unichar_to_utf8 (g_unichar_toupper (g_utf8_get_char (normalized)), initial);
  adw_avatar_set_text (avatar, initial);

  g_autofree char *path = qi_avatar_path (profile);
  g_autoptr(GFile) file = path ? g_file_new_for_path (path) : NULL;
  GFile *previous = g_object_get_data (G_OBJECT (avatar), "qi-avatar-file");
  if ((!file && !previous) || (file && previous && g_file_equal (file, previous))) return;
  GFileMonitor *watch = file ? g_file_monitor_file (file, G_FILE_MONITOR_NONE, NULL, NULL) : NULL;
  g_object_set_data_full (G_OBJECT (avatar), "qi-avatar-watch", watch, g_object_unref);
  g_object_set_data_full (G_OBJECT (avatar), "qi-avatar-file", g_steal_pointer (&file), g_object_unref);
  if (watch)
    g_signal_connect_object (watch, "changed", G_CALLBACK (qi_avatar_reload), avatar, G_CONNECT_SWAPPED);
  qi_avatar_reload (avatar);
}

static void
qi_avatar_changed (GFileMonitor *watch, GFile *file, GFile *other, GFileMonitorEvent event, AdwAvatar *avatar)
{
  g_autofree char *name = g_file_get_basename (file);
  if (g_str_equal (name, "settings-preferences.json")) qi_avatar_sync (avatar);
}

static GtkWidget *
qi_item (BzWindow *self, guint index, gboolean sidebar)
{
  GtkWidget *btn = qi_link (self, index, NULL, sidebar ? "qi-link" : "qi-category");
  GtkWidget *box = qi_box (NULL, FALSE, 10, NULL);
  gtk_button_set_child (GTK_BUTTON (btn), box);
  if (index == LIBRARY)
    {
      AdwAvatar *avatar = ADW_AVATAR (adw_avatar_new (34, NULL, TRUE));
      GFileMonitor *watch = g_object_get_data (G_OBJECT (self), "qi-access-watch");
      if (watch) g_signal_connect_object (watch, "changed", G_CALLBACK (qi_avatar_changed), avatar, 0);
      qi_add (box, GTK_WIDGET (avatar), "qi-account");
      qi_text (box, "", "heading");
      qi_avatar_sync (avatar);
      gtk_widget_set_tooltip_text (btn, qi_title (index));
    }
  else
    {
      g_autofree char *glyph = sidebar ? g_strdup (routes[index].icon) :
          g_strconcat ("category-", routes[index].icon, NULL);
      qi_add (box, qi_icon (glyph, sidebar ? 21 : 30), sidebar ? "qi-glyph" : NULL);
      qi_text (box, qi_title (index), NULL);
    }
  return btn;
}

// These are actual ArcadeGame entries. Only show applications that also pass
// the active store's visibility filters and exist in the local catalog.
static const char *arcade_ids[] = {
  "com.agateau.PixelWheels", "com.github.k4zmu2a.spacecadetpinball",
  "com.github.opentyrian.OpenTyrian", "com.teeworlds.Teeworlds",
  "com.viewizard.AstroMenace", "com.abagames.noiz2sa", "com.abagames.rRootage",
  "com.howlingmoonsoftware.CrayonBall", "com.kaniansky.Tunneler",
  "com.ktechpit.hungrysnake", "com.github.varnholt.dynablaster_revenge",
  "com.voxdsp.PacGal", "com.voxdsp.PoryDrive", "com.tuxpusher.TuxPusher", NULL
};

static GHashTable *
qi_allowed (GListModel *source)
{
  GHashTable *allowed = g_hash_table_new_full (g_str_hash, g_str_equal, g_free, g_object_unref);
  for (guint i = 0; source && i < g_list_model_get_n_items (source); ++i)
    {
      BzEntryGroup *g = g_list_model_get_item (source, i);
      const char *id = bz_entry_group_get_id (g);
      if (!id || bz_entry_group_is_addon (g) || !bz_entry_group_get_title (g))
        { g_object_unref (g); continue; }
      g_hash_table_insert (allowed, g_strdup (id), g);
    }
  return allowed;
}

static GPtrArray *
qi_collect (BzWindow *self, GHashTable *allowed, guint index, guint limit)
{
  GPtrArray *rows = g_ptr_array_new_with_free_func (g_object_unref);
  const char *key = routes[index].category;
  GListModel *source = bz_state_info_get_filtered_entry_groups (self->state);
  BzFlathubState *hub = bz_state_info_get_flathub (self->state);
  GListModel *cats = hub ? bz_flathub_state_get_categories (hub) : NULL;
  g_autoptr(GListModel) ranked = NULL;
  if (!source) return rows;
  // An unavailable or filtered pick must never escape the active catalogue.
  if (index == DISCOVER && !self->qi_limit)
    {
      const char *picks[] = {"org.kde.krita", "org.gnome.Papers", "org.blender.Blender"};
      for (guint i = 0; i < G_N_ELEMENTS (picks) && rows->len < limit; i++)
        {
          BzEntryGroup *pick = g_hash_table_lookup (allowed, picks[i]);
          if (pick) g_ptr_array_add (rows, g_object_ref (pick));
        }
    }
  // Prefer the server's ranking, including new releases. Resolve against the
  // locally filtered model even when a stale cached selection is available.
  for (guint n = 0; cats && n < g_list_model_get_n_items (cats); n++)
    {
      g_autoptr(BzFlathubCategory) category = g_list_model_get_item (cats, n);
      if (g_strcmp0 (key, bz_flathub_category_get_name (category)) == 0)
        {
          ranked = bz_flathub_category_dup_applications (category);
          break;
        }
    }
  for (guint i = 0; ranked && rows->len < limit && i < g_list_model_get_n_items (ranked); i++)
    {
      g_autoptr(GObject) obj = g_list_model_get_item (ranked, i);
      const char *id = BZ_IS_ENTRY_GROUP (obj) ? bz_entry_group_get_id (BZ_ENTRY_GROUP (obj)) :
          GTK_IS_STRING_OBJECT (obj) ? gtk_string_object_get_string (GTK_STRING_OBJECT (obj)) : NULL;
      BzEntryGroup *g = id ? g_hash_table_lookup (allowed, id) : NULL;
      if (g && !g_ptr_array_find (rows, g, NULL)) g_ptr_array_add (rows, g_object_ref (g));
    }
  for (guint i = 0; rows->len < limit && i < g_list_model_get_n_items (source); ++i)
    {
      g_autoptr(BzEntryGroup) g = g_list_model_get_item (source, i);
      const char *id = bz_entry_group_get_id (g);
      if (!id || !g_hash_table_contains (allowed, id) || g_ptr_array_find (rows, g, NULL)) continue;
      if (index == ARCADE ? g_strv_contains (arcade_ids, id) :
          bz_entry_group_has_category (g, key) ||
          (index == CREATE && bz_entry_group_has_category (g, "audiovideo")))
        g_ptr_array_add (rows, g_object_ref (g));
    }
  return rows;
}

static void
qi_details (GtkButton *btn, BzWindow *self)
{
  bz_window_show_group (self, g_object_get_data (G_OBJECT (btn), "group"));
}

static void
qi_pill (GtkButton *btn)
{
  BzEntryGroup *g = g_object_get_data (G_OBJECT (btn), "group");
  const char *id = bz_entry_group_get_id (g);
  gboolean installed = bz_entry_group_get_removable (g) > 0;
  gboolean available = installed || bz_entry_group_get_installable_and_available (g) > 0;
  const char *label = installed ? qi_local ("Open","Abrir","Abrir") :
    available ? qi_local ("Get","Obter","Obtener") : qi_local ("View","Ver","Ver");
  gtk_button_set_label (btn, label);
  gtk_actionable_set_action_name (GTK_ACTIONABLE (btn), NULL);
  // The boolean is auto-confirm for install and animate for show-group.
  gtk_actionable_set_action_target_value (GTK_ACTIONABLE (btn),
    installed ? g_variant_new_string (id) : g_variant_new ("(sb)", id, !available));
  gtk_actionable_set_action_name (GTK_ACTIONABLE (btn), installed ? "window.launch-group" :
      available ? "window.install-group" : "window.show-group");
}

// Mini-icons are only placeholders. Resolve full AppStream artwork without
// blocking the UI and stop listening when the card leaves the page.
static void
qi_artwork (BzResult *result, GParamSpec *pspec, GtkImage *image)
{
  BzEntry *entry = bz_result_get_object (result);
  if (entry && bz_entry_get_icon_paintable (entry))
    gtk_image_set_from_paintable (image, bz_entry_get_icon_paintable (entry));
}

static GtkWidget *
qi_card (BzWindow *self, BzEntryGroup *g, gboolean feature)
{
  GtkWidget *box = qi_box (NULL, FALSE, 8, feature ? "qi-feature" : "qi-row");
  GtkWidget *btn = qi_add (box, gtk_button_new (), "flat");
  GtkWidget *face = qi_box (NULL, FALSE, feature ? 20 : 12, NULL);
  GtkWidget *labels = qi_box (NULL, TRUE, feature ? 7 : 2, NULL);
  GIcon *icon = bz_entry_group_get_mini_icon (g);
  GtkWidget *art = icon ? gtk_image_new_from_gicon (icon) : qi_icon ("categories", 50);
  BzResult *result = bz_entry_group_dup_ui_entry (g);
  gtk_image_set_pixel_size (GTK_IMAGE (art), feature ? 126 : 68);
  if (result)
    {
      g_object_set_data_full (G_OBJECT (art), "qi-result", result, g_object_unref);
      g_signal_connect_object (result, "notify::object", G_CALLBACK (qi_artwork), art, 0);
      qi_artwork (result, NULL, GTK_IMAGE (art));
    }
  gtk_widget_set_hexpand (btn, TRUE);
  gtk_button_set_child (GTK_BUTTON (btn), face);
  gtk_widget_set_valign (labels, GTK_ALIGN_CENTER);
  if (feature)
    {
      const char *id = bz_entry_group_get_id (g);
      const char *story = g_strcmp0 (id, "org.kde.krita") == 0 ?
        qi_local ("Paint a landscape", "Pinte uma paisagem", "Pinta un paisaje") :
        g_strcmp0 (id, "org.gnome.Papers") == 0 ?
        qi_local ("Read and annotate", "Leia e anote", "Lee y anota") :
        g_strcmp0 (id, "org.blender.Blender") == 0 ?
        qi_local ("Create in 3D", "Crie em 3D", "Crea en 3D") :
        bz_entry_group_get_developer (g);
      qi_text (labels, story, "qi-kicker");
    }
  else
    qi_add (face, art, NULL);
  qi_add (face, labels, NULL);
  GtkWidget *name = qi_text (labels, bz_entry_group_get_title (g), feature ? "qi-big" : "heading");
  GtkWidget *desc = qi_text (labels, bz_entry_group_get_description (g), "qi-desc");
  if (feature)
    {
      gtk_label_set_wrap (GTK_LABEL (desc), TRUE);
      gtk_label_set_lines (GTK_LABEL (desc), 3);
      gtk_label_set_wrap (GTK_LABEL (name), TRUE);
      gtk_label_set_lines (GTK_LABEL (name), 2);
      qi_add (face, art, NULL);
    }
  else
    {
      GtkWidget *get = qi_add (box, gtk_button_new (), "qi-get");
      gtk_widget_set_valign (get, GTK_ALIGN_CENTER);
      g_object_set_data_full (G_OBJECT (get), "group", g_object_ref (g), g_object_unref);
      g_signal_connect_object (g, "notify::removable", G_CALLBACK (qi_pill), get, G_CONNECT_SWAPPED);
      g_signal_connect_object (g, "notify::installable-and-available", G_CALLBACK (qi_pill), get, G_CONNECT_SWAPPED);
      qi_pill (GTK_BUTTON (get));
    }
  g_object_set_data_full (G_OBJECT (btn), "group", g_object_ref (g), g_object_unref);
  g_signal_connect_object (btn, "clicked", G_CALLBACK (qi_details), self, 0);
  return box;
}

static void
qi_more (GtkButton *btn, BzWindow *self)
{
  // Append in place. Rebuilding the carousel and the first rows resets
  // the adjustment and discards the focus chain and loaded artwork.
  GtkWidget *grid = gtk_widget_get_prev_sibling (GTK_WIDGET (btn));
  guint cols = GPOINTER_TO_UINT (g_object_get_data (G_OBJECT (self), "qi-columns"));
  guint skip = GPOINTER_TO_UINT (g_object_get_data (G_OBJECT (btn), "qi-skip"));
  guint next = self->qi_limit + 24;
  if (!GTK_IS_GRID (grid) || !cols || bz_state_info_get_busy (self->state)) return;
  g_autoptr(GHashTable) allowed = qi_allowed (bz_state_info_get_filtered_entry_groups (self->state));
  g_autoptr(GPtrArray) rows = qi_collect (self, allowed, self->qi_route, next + skip + 1);
  for (guint i = self->qi_limit; i < next && i + skip < rows->len; i++)
    {
      GtkWidget *card = qi_card (self, rows->pdata[i + skip], FALSE);
      gtk_grid_attach (GTK_GRID (grid), card, i % cols, i / cols, 1, 1);
      if (i == self->qi_limit && gtk_widget_has_visible_focus (GTK_WIDGET (btn)))
        gtk_widget_grab_focus (gtk_widget_get_first_child (card));
    }
  self->qi_limit = next;
  if (rows->len <= next + skip)
    gtk_box_remove (self->qi_catalog, GTK_WIDGET (btn));
}

static GtkWidget *
qi_grid (GtkWidget *box)
{
  GtkWidget *grid = qi_add (box, gtk_grid_new (), NULL);
  gtk_grid_set_column_homogeneous (GTK_GRID (grid), TRUE);
  gtk_grid_set_column_spacing (GTK_GRID (grid), 28);
  gtk_widget_set_hexpand (grid, TRUE);
  return grid;
}

static void
qi_show_page (GtkButton *button, GtkWidget *page)
{
  GtkWidget *slider = gtk_widget_get_ancestor (page, ADW_TYPE_CAROUSEL);
  if (slider)
    adw_carousel_scroll_to (ADW_CAROUSEL (slider), page, TRUE);
}

static void
qi_page_dots (GtkWidget *box, AdwCarousel *slider)
{
  // The native indicator can paint beyond its measured width. Let the
  // buttons size the row and keep the animation above them, click-through.
  GtkWidget *overlay = qi_add (box, gtk_overlay_new (), NULL);
  GtkWidget *dots = adw_carousel_indicator_dots_new ();
  GtkWidget *targets = qi_box (NULL, FALSE, 0, NULL);
  gtk_widget_set_halign (overlay, GTK_ALIGN_CENTER);
  adw_carousel_indicator_dots_set_carousel (ADW_CAROUSEL_INDICATOR_DOTS (dots), slider);
  gtk_box_set_homogeneous (GTK_BOX (targets), TRUE);
  gtk_overlay_set_child (GTK_OVERLAY (overlay), targets);
  gtk_widget_set_halign (dots, GTK_ALIGN_CENTER);
  gtk_widget_set_can_target (dots, FALSE);
  gtk_overlay_add_overlay (GTK_OVERLAY (overlay), dots);
  for (guint i = 0; i < adw_carousel_get_n_pages (slider); i++)
    {
      GtkWidget *button = qi_add (targets, gtk_button_new (), "qi-page-dot");
      g_autofree char *label = g_strdup_printf ("%s %u", qi_local ("Page", "Página", "Página"), i + 1);
      gtk_widget_set_cursor_from_name (button, "pointer");
      gtk_widget_set_tooltip_text (button, label);
      gtk_accessible_update_property (GTK_ACCESSIBLE (button), GTK_ACCESSIBLE_PROPERTY_LABEL, label, -1);
      g_signal_connect_object (button, "clicked", G_CALLBACK (qi_show_page),
                               adw_carousel_get_nth_page (slider, i), 0);
    }
}

static void
qi_fit_hero (BzWindow *self, GtkWidget *banner)
{
  int height = gtk_widget_get_height (GTK_WIDGET (self->qi_scroll));
  int target = height ? CLAMP ((int) (height * .38), 208, 404) : 268;
  gtk_widget_set_size_request (banner, -1, target);
  GtkWidget *face = gtk_button_get_child (GTK_BUTTON (gtk_widget_get_first_child (banner)));
  GtkWidget *image = gtk_widget_get_last_child (face);
  int width = gtk_widget_get_width (GTK_WIDGET (self->qi_scroll));
  gtk_image_set_pixel_size (GTK_IMAGE (image), CLAMP (width / 5, 92, MIN (204, target - 52)));
}

static void
qi_section (BzWindow *self, GHashTable *allowed, guint index, gboolean entire, gboolean featured)
{
  guint limit = entire ? self->qi_limit : 6;
  guint skip = featured ? 4 : 0;
  g_autoptr(GPtrArray) rows = qi_collect (self, allowed, index, limit + skip + 1);
  if (!rows->len) return;
  GtkWidget *box = GTK_WIDGET (self->qi_catalog);
  int cols = gtk_widget_get_width (GTK_WIDGET (self->qi_scroll)) < 740 ? 1 : 2;
  if (featured && index == DISCOVER && rows->len >= 3)
    {
      skip = 3;
      qi_text (box, qi_title (index), "qi-discover-title");
      GtkWidget *banner = qi_add (box, qi_card (self, rows->pdata[0], TRUE), "qi-hero");
      qi_fit_hero (self, banner);
      GtkWidget *stories = qi_box (box, cols == 1, 16, "qi-stories");
      gtk_box_set_homogeneous (GTK_BOX (stories), TRUE);
      for (guint i = 1; i < skip; i++)
        qi_add (stories, qi_card (self, rows->pdata[i], TRUE), NULL);
      if (rows->len == skip) return;
    }
  else if (featured && rows->len > skip)
    {
      GtkWidget *slider = qi_add (box, adw_carousel_new (), "qi-carousel");
      adw_carousel_set_spacing (ADW_CAROUSEL (slider), 14);
      adw_carousel_set_allow_scroll_wheel (ADW_CAROUSEL (slider), FALSE);
      for (guint i = 0; i < skip; i += cols)
        {
          GtkWidget *page = qi_box (NULL, FALSE, 14, NULL);
          gtk_box_set_homogeneous (GTK_BOX (page), TRUE);
          gtk_widget_set_hexpand (page, TRUE);
          for (int j = 0; j < cols; ++j)
            qi_add (page, qi_card (self, rows->pdata[i+j], TRUE), NULL);
          adw_carousel_append (ADW_CAROUSEL (slider), page);
        }
      qi_page_dots (box, ADW_CAROUSEL (slider));
    }
  else skip = 0;
  if (!entire)
    {
      GtkWidget *line = qi_box (box, FALSE, 6, "qi-section");
      if (self->qi_route == CATEGORIES)
        gtk_widget_add_css_class (line, "qi-after-categories");
      qi_text (line, index == DISCOVER ? qi_local ("Trending", "Em alta", "Tendencias") : qi_title (index), "qi-heading");
      if (rows->len > limit + skip)
        {
          GtkWidget *more = qi_link (self, index, line, "qi-see");
          gtk_button_set_label (GTK_BUTTON (more), qi_local ("See All","Ver tudo","Ver todo"));
          g_object_set_data (G_OBJECT (more), "entire", GINT_TO_POINTER (1));
        }
    }
  GtkWidget *grid = qi_grid (box);
  guint count = MIN (limit, rows->len - skip);
  for (guint i = 0; i < count; ++i)
    {
      GtkWidget *card = qi_card (self, rows->pdata[i+skip], FALSE);
      if (!entire && i / cols == (count - 1) / cols)
        gtk_widget_add_css_class (card, "qi-last-row");
      gtk_grid_attach (GTK_GRID (grid), card, i%cols, i/cols, 1, 1);
    }
  if (entire && rows->len > limit + skip)
    {
      GtkWidget *more = qi_add (box, gtk_button_new_with_label (qi_local ("Show More","Mostrar mais","Mostrar más")), "pill");
      g_object_set_data (G_OBJECT (more), "qi-skip", GUINT_TO_POINTER (skip));
      gtk_widget_add_css_class (more, "qi-more");
      gtk_widget_set_halign (more, GTK_ALIGN_CENTER);
      g_signal_connect_object (more, "clicked", G_CALLBACK (qi_more), self, 0);
    }
}

static void
qi_render (BzWindow *self)
{
  if (!self->state || !self->qi_catalog || bz_state_info_get_busy (self->state)) return;
  guint route = self->qi_route;
  GtkWidget *box = GTK_WIDGET (self->qi_catalog), *child;
  while ((child = gtk_widget_get_first_child (box))) gtk_box_remove (self->qi_catalog, child);
  if (route == LIBRARY || route == UPDATES) return;
  g_autoptr(GHashTable) allowed = qi_allowed (bz_state_info_get_filtered_entry_groups (self->state));
  guint columns = gtk_widget_get_width (GTK_WIDGET (self->qi_scroll)) < 740 ? 1 : 2;
  g_object_set_data (G_OBJECT (self), "qi-columns", GUINT_TO_POINTER (columns));
  if (route == CATEGORIES)
    {
      const guint indexes[] = {9, DEVELOP, 10, PLAY, CREATE, 11, WORK, 12, 13, 14, 15, 17};
      GtkWidget *grid = qi_grid (box);
      int cols = columns == 2 ? 3 : 1;
      for (guint i=0; i<G_N_ELEMENTS (indexes); i++)
        gtk_grid_attach (GTK_GRID (grid), qi_item (self, indexes[i], FALSE), i%cols, i/cols, 1, 1);
      qi_section (self, allowed, 15, FALSE, FALSE);
    }
  else if (route == DISCOVER && self->qi_limit == 0)
    {
      qi_section (self, allowed, DISCOVER, FALSE, TRUE);
      qi_section (self, allowed, CREATE, FALSE, FALSE);
      qi_section (self, allowed, WORK, FALSE, FALSE);
      qi_section (self, allowed, 17, FALSE, FALSE);
      qi_section (self, allowed, 15, FALSE, FALSE);
      qi_section (self, allowed, PLAY, FALSE, FALSE);
      qi_section (self, allowed, 16, FALSE, FALSE);
    }
  else qi_section (self, allowed, route, TRUE, route < CATEGORIES && route != DISCOVER);
  if (!gtk_widget_get_first_child (box))
    {
      gboolean empty = !g_hash_table_size (allowed);
      GtkWidget *status = qi_box (box, TRUE, 10, "qi-empty");
      gtk_widget_set_vexpand (status, TRUE);
      gtk_widget_set_valign (status, GTK_ALIGN_CENTER);
      gtk_widget_set_halign (status, GTK_ALIGN_CENTER);
      qi_add (status, qi_icon (empty ? "discover" : "categories", 54), "qi-glyph");
      GtkWidget *title = qi_text (status, empty ?
          qi_local ("No apps available", "Nenhum app disponível", "No hay apps disponibles") :
          qi_local ("No apps in this category", "Nenhum app nesta categoria", "No hay apps en esta categoría"), "qi-heading");
      GtkWidget *hint = qi_text (status, empty ?
          qi_local ("Check your connection and refresh the catalog.", "Verifique a conexão e atualize o catálogo.", "Comprueba la conexión y actualiza el catálogo.") :
          qi_local ("Try a different category or review your filters.", "Escolha outra categoria ou revise os filtros.", "Elige otra categoría o revisa los filtros."), "qi-desc");
      gtk_label_set_xalign (GTK_LABEL (title), .5);
      gtk_label_set_xalign (GTK_LABEL (hint), .5);
      gtk_label_set_wrap (GTK_LABEL (hint), TRUE);
      gtk_label_set_justify (GTK_LABEL (hint), GTK_JUSTIFY_CENTER);
      gtk_label_set_ellipsize (GTK_LABEL (hint), PANGO_ELLIPSIZE_NONE);
      GtkWidget *refresh = qi_add (status, gtk_button_new_with_label (
          qi_local ("Try Again", "Tentar novamente", "Volver a intentar")), "pill");
      gtk_widget_add_css_class (refresh, "suggested-action");
      gtk_widget_set_halign (refresh, GTK_ALIGN_CENTER);
      gtk_actionable_set_action_name (GTK_ACTIONABLE (refresh), "app.sync-remotes");
    }
}

static void
qi_sync (BzWindow *self)
{
  const char *page = adw_view_stack_get_visible_child_name (self->main_view_stack);
  guint selected = self->qi_route;
  const char *text = qi_title (selected);
  if (g_strcmp0 (page,"search")==0) { selected = 99; text = qi_local ("Search", "Buscar", "Buscar"); }
  if (g_strcmp0 (page,"installed")==0) { selected = LIBRARY; text = qi_title (selected); }
  if (g_strcmp0 (page,"flathub")==0) { selected = 99; text = _("Explore"); }
  if (g_strcmp0 (page,"browse")==0) { selected = 99; text = _("Curated"); }
  gboolean floating = selected == DISCOVER && !self->qi_limit && g_strcmp0 (page, "tahoe") == 0;
  gtk_label_set_text (self->qi_title, floating ? "" : text);
  adw_toolbar_view_set_extend_content_to_top_edge (self->toolbar_view, floating);
  if (floating)
    gtk_widget_add_css_class (GTK_WIDGET (self->toolbar_view), "qi-floating");
  else
    gtk_widget_remove_css_class (GTK_WIDGET (self->toolbar_view), "qi-floating");
  for (guint i=0; i<=LIBRARY; ++i)
    {
      if (selected == i) gtk_widget_add_css_class (self->qi_buttons[i], "qi-chosen");
      else gtk_widget_remove_css_class (self->qi_buttons[i], "qi-chosen");
    }
}

static void
qi_select (BzWindow *self, guint index)
{
  self->qi_route = index;
  if (*bz_search_page_get_text (self->search_page))
    bz_search_page_set_text (self->search_page, "");
  self->qi_limit = index == DISCOVER ? 0 : 24;
  adw_navigation_view_pop_to_tag (self->navigation_view, "main");
  adw_view_stack_set_visible_child_name (self->main_view_stack,
      index == LIBRARY ? "installed" : index == UPDATES ? "updates" : "tahoe");
  if (adw_overlay_split_view_get_collapsed (self->qi_split))
    adw_overlay_split_view_set_show_sidebar (self->qi_split, FALSE);
  gtk_adjustment_set_value (gtk_scrolled_window_get_vadjustment (self->qi_scroll), 0);
  qi_sync (self);
  qi_render (self);
}

static void
qi_field (BzWindow *self)
{
  GtkWidget *entry = g_object_get_data (G_OBJECT (self), "qi-field");
  AdwClamp *clamp = g_object_get_data (G_OBJECT (self), "qi-clamp");
  gboolean compact = adw_overlay_split_view_get_collapsed (self->qi_split);
  if (compact == (gtk_widget_get_parent (entry) == GTK_WIDGET (clamp))) return;
  g_object_ref (entry);
  gtk_widget_set_visible (GTK_WIDGET (clamp), compact);
  if (compact)
    {
      gtk_box_remove (self->qi_search, entry);
      adw_clamp_set_child (clamp, entry);
      gtk_widget_remove_css_class (entry, "qi-search");
    }
  else
    {
      adw_clamp_set_child (clamp, NULL);
      qi_add (GTK_WIDGET (self->qi_search), entry, "qi-search");
    }
  g_object_unref (entry);
}

static void
qi_search (GtkEditable *entry, GParamSpec *pspec, BzWindow *self)
{
  const char *query = gtk_editable_get_text (GTK_EDITABLE (entry));
  if (!*query) {
    if (!g_strcmp0 (adw_view_stack_get_visible_child_name (self->main_view_stack), "search"))
      qi_select (self, self->qi_route);
    return;
  }
  adw_navigation_view_pop_to_tag (self->navigation_view, "main");
  adw_view_stack_set_visible_child_name (self->main_view_stack, "search");
}

static void
qi_share (GSimpleAction *action, GVariant *parameter, BzWindow *self)
{
  AdwNavigationPage *page = adw_navigation_view_get_visible_page (self->navigation_view);
  BzEntryGroup *group = g_object_get_data (G_OBJECT (page), "bz-entry-group");
  if (!group) return;
  const char *id = bz_entry_group_get_id (group);
  g_autofree char *address = bz_entry_group_get_is_flathub (group)
    ? g_strconcat ("https://flathub.org/apps/", id, NULL) : g_strconcat ("appstream://", id, NULL);
  gdk_clipboard_set_text (gtk_widget_get_clipboard (GTK_WIDGET (self)), address);
  bz_window_add_toast (self, adw_toast_new (qi_local ("Link copied", "Link copiado", "Enlace copiado")));
}

static gboolean
qi_refresh (gpointer data)
{
  BzWindow *self = data;
  g_object_set_data (G_OBJECT (self), "qi-pending", NULL);
  if (self->qi_catalog && gtk_widget_get_mapped (GTK_WIDGET (self)))
    {
      GListModel *updates = bz_state_info_get_available_updates (self->state);
      guint count = updates ? g_list_model_get_n_items (updates) : 0;
      gtk_label_set_text (self->qi_update_status, count ? "" :
          qi_local ("No pending updates", "Nenhuma atualização pendente", "No hay actualizaciones pendientes"));
      gtk_widget_set_visible (GTK_WIDGET (self->qi_update_status), !count);
      qi_render (self);
    }
  return G_SOURCE_REMOVE;
}

static void
qi_schedule (BzWindow *self)
{
  if (g_object_get_data (G_OBJECT (self), "qi-pending")) return;
  g_object_set_data (G_OBJECT (self), "qi-pending", GINT_TO_POINTER (1));
  g_timeout_add_full (G_PRIORITY_DEFAULT_IDLE, 100, qi_refresh, g_object_ref (self), g_object_unref);
}

// Both the header and viewport notify during allocation. Resize the hero
// and the scrolling inset together after GTK finishes that layout pass.
static gboolean
qi_apply_size (gpointer data)
{
  BzWindow *self = data;
  g_object_set_data (G_OBJECT (self), "qi-resizing", NULL);
  if (!self->qi_catalog || !gtk_widget_get_mapped (GTK_WIDGET (self)))
    return G_SOURCE_REMOVE;
  int inset = adw_toolbar_view_get_extend_content_to_top_edge (self->toolbar_view)
    ? adw_toolbar_view_get_top_bar_height (self->toolbar_view) : 0;
  gtk_widget_set_margin_top (GTK_WIDGET (self->qi_catalog), inset);
  // Reserve the floating controls' height in the native track and drag area.
  gtk_widget_set_margin_top (gtk_scrolled_window_get_vscrollbar (self->qi_scroll), inset);
  guint columns = gtk_widget_get_width (GTK_WIDGET (self->qi_scroll)) < 740 ? 1 : 2;
  GtkWidget *first = gtk_widget_get_first_child (GTK_WIDGET (self->qi_catalog));
  GtkWidget *banner = first ? gtk_widget_get_next_sibling (first) : NULL;
  if (banner && gtk_widget_has_css_class (banner, "qi-hero")) qi_fit_hero (self, banner);
  if (columns != GPOINTER_TO_UINT (g_object_get_data (G_OBJECT (self), "qi-columns")))
    qi_schedule (self);
  return G_SOURCE_REMOVE;
}

static void
qi_size (BzWindow *self)
{
  if (g_object_get_data (G_OBJECT (self), "qi-resizing")) return;
  g_object_set_data (G_OBJECT (self), "qi-resizing", GINT_TO_POINTER (1));
  g_idle_add_full (G_PRIORITY_HIGH_IDLE, qi_apply_size, g_object_ref (self), g_object_unref);
}

// Keep the page and GTK's focus chain intact across compositor focus changes.
// Only intentional keyboard navigation can reveal the sidebar ring.
static void
qi_nav_reset (GtkWindow *window, GParamSpec *pspec, gpointer data)
{
  gtk_widget_remove_css_class (GTK_WIDGET (window), "qi-nav-focus");
}

static gboolean
qi_nav_input (GtkEventControllerLegacy *controller, GdkEvent *event, gpointer data)
{
  GtkWidget *window = data;
  switch (gdk_event_get_event_type (event))
    {
    case GDK_BUTTON_PRESS:
    case GDK_TOUCH_BEGIN:
      gtk_widget_remove_css_class (window, "qi-nav-focus");
      break;
    case GDK_KEY_PRESS:
      if (gdk_event_get_modifier_state (event) &
          (GDK_CONTROL_MASK | GDK_ALT_MASK | GDK_SUPER_MASK | GDK_META_MASK))
        break;
      switch (gdk_key_event_get_keyval (event))
        {
        case GDK_KEY_Tab:
        case GDK_KEY_ISO_Left_Tab:
        case GDK_KEY_Up:
        case GDK_KEY_Down:
        case GDK_KEY_Left:
        case GDK_KEY_Right:
          gtk_widget_add_css_class (window, "qi-nav-focus");
          break;
        }
      break;
    default:
      break;
    }
  return GDK_EVENT_PROPAGATE;
}

// GTK also reveals overlay indicators on pointer motion. Gate the visible
// range on actual adjustment changes, keeping the native drag target intact.
static gboolean
qi_scroll_idle (gpointer bar)
{
  g_object_steal_data (bar, "qi-scroll-timer");
  gtk_widget_remove_css_class (bar, "qi-scrolling");
  return G_SOURCE_REMOVE;
}

static void
qi_cancel_scroll (gpointer timer)
{
  g_source_remove (GPOINTER_TO_UINT (timer));
}

static void
qi_scrolling (GtkAdjustment *adjustment, GtkWidget *bar)
{
  gtk_widget_add_css_class (bar, "qi-scrolling");
  g_object_set_data_full (G_OBJECT (bar), "qi-scroll-timer",
                          GUINT_TO_POINTER (g_timeout_add (700, qi_scroll_idle, bar)),
                          qi_cancel_scroll);
}

static void
qi_watch_scroll (GtkWidget *widget)
{
  if (GTK_IS_SCROLLED_WINDOW (widget))
    {
      GtkScrolledWindow *scroll = GTK_SCROLLED_WINDOW (widget);
      GtkWidget *bar = gtk_scrolled_window_get_vscrollbar (scroll);
      gtk_widget_add_css_class (bar, "qi-indicator");
      g_signal_connect_object (gtk_scrolled_window_get_vadjustment (scroll), "value-changed",
                               G_CALLBACK (qi_scrolling), bar, 0);
    }
  for (GtkWidget *child = gtk_widget_get_first_child (widget); child;
       child = gtk_widget_get_next_sibling (child))
    qi_watch_scroll (child);
}

static void
qi_setup (BzWindow *self)
{
  qi_focus_attach (GTK_WINDOW (self));
  qi_sidebar_peek (self->qi_split);
  GtkEventController *nav = gtk_event_controller_legacy_new ();
  gtk_event_controller_set_propagation_phase (nav, GTK_PHASE_CAPTURE);
  g_signal_connect (nav, "event", G_CALLBACK (qi_nav_input), self);
  gtk_widget_add_controller (GTK_WIDGET (self), nav);
  g_signal_connect (self, "notify::is-active", G_CALLBACK (qi_nav_reset), NULL);
  qi_style (self);
  qi_watch_scroll (GTK_WIDGET (self));
  g_signal_connect_object (self, "map", G_CALLBACK (qi_size), self, G_CONNECT_SWAPPED);
  g_signal_connect_object (self->toolbar_view, "notify::top-bar-height", G_CALLBACK (qi_size), self, G_CONNECT_SWAPPED);
  g_signal_connect_object (self->toolbar_view, "notify::extend-content-to-top-edge", G_CALLBACK (qi_size), self, G_CONNECT_SWAPPED);
  qi_controls (self);
  g_object_set (gtk_settings_get_default (), "gtk-decoration-layout", "close,minimize,maximize:", NULL);
  GtkWidget *entry = GTK_WIDGET (gtk_widget_get_template_child (GTK_WIDGET (self->search_page), BZ_TYPE_SEARCH_PAGE, "search_bar"));
  g_object_set_data (G_OBJECT (self), "qi-field", entry);
  g_object_set_data (G_OBJECT (self), "qi-clamp", gtk_widget_get_parent (entry));
  g_object_set (entry, "placeholder", qi_local ("Search", "Buscar", "Buscar"), NULL);
  gtk_widget_set_size_request (entry, -1, 30);
  g_signal_connect_object (entry, "notify::text", G_CALLBACK (qi_search), self, 0);
  g_signal_connect_object (self->qi_split, "notify::collapsed", G_CALLBACK (qi_field), self, G_CONNECT_SWAPPED);
  qi_field (self);
  for (guint i=0; i<=LIBRARY; ++i)
    {
      self->qi_buttons[i] = qi_item (self, i, TRUE);
      gtk_box_append (i == LIBRARY ? self->qi_profile : self->qi_links, self->qi_buttons[i]);
    }
  g_autoptr(GSimpleAction) share = g_simple_action_new ("share-app", NULL);
  g_signal_connect_object (share, "activate", G_CALLBACK (qi_share), self, 0);
  g_action_map_add_action (G_ACTION_MAP (self), G_ACTION (share));
  g_signal_connect_object (self->main_view_stack, "notify::visible-child-name", G_CALLBACK (qi_sync), self, G_CONNECT_SWAPPED);
  g_signal_connect_object (self->state, "notify::busy", G_CALLBACK (qi_schedule), self, G_CONNECT_SWAPPED);
  g_signal_connect_object (self->state, "notify::flathub", G_CALLBACK (qi_schedule), self, G_CONNECT_SWAPPED);
  g_signal_connect_object (self, "map", G_CALLBACK (qi_schedule), self, G_CONNECT_SWAPPED);
  g_signal_connect_object (gtk_scrolled_window_get_hadjustment (self->qi_scroll), "changed", G_CALLBACK (qi_size), self, G_CONNECT_SWAPPED);
  g_signal_connect_object (gtk_scrolled_window_get_vadjustment (self->qi_scroll), "notify::page-size", G_CALLBACK (qi_size), self, G_CONNECT_SWAPPED);
  GListModel *sources[] = {bz_state_info_get_filtered_entry_groups (self->state),
                           bz_state_info_get_available_updates (self->state)};
  for (guint i=0; i<G_N_ELEMENTS (sources); ++i)
    if (sources[i]) g_signal_connect_object (sources[i], "items-changed", G_CALLBACK (qi_schedule), self, G_CONNECT_SWAPPED);
  qi_select (self, DISCOVER);
}
