/* One ordered list per Finder process. Publish changes only after the
 * replacement succeeds so all windows see the same committed state. */
static GListStore *qi_albums;
static GFile *qi_album_file;
static char *qi_album_etag;
static gboolean qi_album_invalid;

static const char *
qi_album_uri (GtkStringObject *item)
{
    return g_object_get_data (G_OBJECT (item), "uri");
}

static GtkStringObject *
qi_album_new (const char *uri, const char *label)
{
    GtkStringObject *item = gtk_string_object_new (label);
    g_object_set_data_full (G_OBJECT (item), "uri", g_strdup (uri), g_free);
    return item;
}

static gboolean
qi_album_write (GPtrArray *items)
{
    GVariantBuilder builder;
    g_variant_builder_init (&builder, G_VARIANT_TYPE ("a(ss)"));
    for (guint i = 0; i < items->len; i++) {
        GtkStringObject *item = items->pdata[i];
        g_variant_builder_add (&builder, "(ss)", qi_album_uri (item), gtk_string_object_get_string (item));
    }
    g_autoptr(GVariant) data = g_variant_ref_sink (g_variant_builder_end (&builder));
    g_autofree char *text = g_variant_print (data, TRUE);
    char *etag = NULL;
    if (qi_album_invalid || !g_file_replace_contents (qi_album_file, text, strlen (text),
            qi_album_etag, FALSE, G_FILE_CREATE_PRIVATE, &etag, NULL, NULL))
        return FALSE;
    g_free (qi_album_etag);
    qi_album_etag = etag;
    return TRUE;
}

static void
qi_album_init (void)
{
    if (qi_albums) return;
    qi_albums = g_list_store_new (GTK_TYPE_STRING_OBJECT);
    g_autofree char *dir = g_build_filename (g_get_user_config_dir (), "quickintosh", NULL);
    g_mkdir_with_parents (dir, 0700);
    qi_album_file = g_file_new_build_filename (dir, "finder-albums", NULL);
    g_autoptr(GError) error = NULL;
    g_autofree char *text = NULL;
    g_autoptr(GPtrArray) items = g_ptr_array_new_with_free_func (g_object_unref);
    if (g_file_load_contents (qi_album_file, NULL, &text, NULL, &qi_album_etag, &error)) {
        g_autoptr(GVariant) data = g_variant_parse (G_VARIANT_TYPE ("a(ss)"), text, NULL, NULL, NULL);
        if (!data) {
            qi_album_invalid = TRUE;
            return;
        }
        GVariantIter iter;
        const char *uri, *name;
        g_variant_iter_init (&iter, data);
        while (g_variant_iter_next (&iter, "(&s&s)", &uri, &name)) {
            if (!g_str_has_prefix (uri, "file:///") || !*name) {
                qi_album_invalid = TRUE;
                return;
            }
            g_ptr_array_add (items, qi_album_new (uri, name));
        }
    } else if (g_error_matches (error, G_IO_ERROR, G_IO_ERROR_NOT_FOUND)) {
        const GUserDirectory defaults[] = {
            G_USER_DIRECTORY_TEMPLATES, G_USER_DIRECTORY_PUBLIC_SHARE, G_USER_DIRECTORY_MUSIC,
            G_USER_DIRECTORY_PICTURES, G_USER_DIRECTORY_DOCUMENTS, G_USER_DIRECTORY_DOWNLOAD,
            G_USER_DIRECTORY_DESKTOP
        };
        g_autoptr(GHashTable) seen = g_hash_table_new (g_str_hash, g_str_equal);
        for (guint i = 0; i < G_N_ELEMENTS (defaults); i++) {
            const char *path = g_get_user_special_dir (defaults[i]);
            if (!path || g_str_equal (path, g_get_home_dir ()) ||
                !g_hash_table_add (seen, (gpointer) path)) continue;
            g_autofree char *name = g_filename_display_basename (path);
            g_autofree char *uri = g_filename_to_uri (path, NULL, NULL);
            if (uri) g_ptr_array_add (items, qi_album_new (uri, name));
        }
        qi_album_write (items);
    } else {
        qi_album_invalid = TRUE;
        return;
    }
    g_list_store_splice (qi_albums, 0, 0, items->pdata, items->len);
}

static char *
qi_album_key (const char *name)
{
    g_autofree char *folded = g_utf8_casefold (name, -1);
    return g_utf8_normalize (folded, -1, G_NORMALIZE_DEFAULT_COMPOSE);
}

/* A NULL old item inserts, NULL replacement removes. Identity guards
 * against stale edits or drag operations from another window. */
static const char *
qi_album_edit (GtkStringObject *old, GtkStringObject *replacement, guint position)
{
    qi_album_init ();
    guint count = g_list_model_get_n_items (G_LIST_MODEL (qi_albums));
    guint index = count;
    if (old && !g_list_store_find (qi_albums, old, &index))
        return qi_label ("Album changed", "O álbum foi alterado", "El álbum cambió");
    g_autoptr(GPtrArray) items = g_ptr_array_new_with_free_func (g_object_unref);
    g_autofree char *key = replacement ? qi_album_key (gtk_string_object_get_string (replacement)) : NULL;
    if (key && !*g_strstrip (key))
        return qi_label ("Enter a name", "Digite um nome", "Introduce un nombre");
    for (guint i = 0; i < count; i++) {
        if (i == index) continue;
        GtkStringObject *item = g_list_model_get_item (G_LIST_MODEL (qi_albums), i);
        g_ptr_array_add (items, item);
        if (!replacement) continue;
        if (g_str_equal (qi_album_uri (item), qi_album_uri (replacement)))
            return qi_label ("Folder already in Albums", "Esta pasta já está em Álbuns", "La carpeta ya está en Álbumes");
        g_autofree char *other = qi_album_key (gtk_string_object_get_string (item));
        if (g_str_equal (key, other))
            return qi_label ("Name already in use", "Este nome já está em uso", "Este nombre ya está en uso");
    }
    if (replacement)
        g_ptr_array_insert (items, MIN (position, items->len), g_object_ref (replacement));
    if (!qi_album_write (items))
        return qi_label ("Could not save Albums", "Não foi possível salvar Álbuns", "No se pudo guardar Álbumes");
    g_list_store_splice (qi_albums, 0, count, items->pdata, items->len);
    return NULL;
}
