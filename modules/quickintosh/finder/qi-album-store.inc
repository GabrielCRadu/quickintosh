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

/* A parent is a group id or a shortcut URI, never a filesystem move. */
static const char *qi_groups[] = { "pinned", "albums", "other" };

static const char *
qi_parent (GtkStringObject *item)
{
    const char *id = g_object_get_data (G_OBJECT (item), "parent");
    return id ? id : "albums";
}

static void
qi_set_parent (GtkStringObject *item, const char *id)
{
    g_object_set_data_full (G_OBJECT (item), "parent", g_strdup (id), g_free);
}

static int
qi_builtin (GtkStringObject *item)
{
    const char *id = qi_album_uri (item);
    return g_str_has_prefix (id, "qi:") ? atoi (id + 3) : -1;
}

static GtkStringObject *
qi_lookup (const char *uri)
{
    for (guint i = 0; i < g_list_model_get_n_items (G_LIST_MODEL (qi_albums)); i++) {
        g_autoptr(GtkStringObject) item = g_list_model_get_item (G_LIST_MODEL (qi_albums), i);
        if (g_str_equal (qi_album_uri (item), uri)) return item; /* borrowed from store */
    }
    return NULL;
}

static gboolean
qi_can_place (GtkStringObject *item, const char *parent)
{
    for (guint depth = 0; depth <= g_list_model_get_n_items (G_LIST_MODEL (qi_albums)); depth++) {
        for (guint i = 0; i < G_N_ELEMENTS (qi_groups); i++)
            if (g_str_equal (parent, qi_groups[i])) return TRUE;
        GtkStringObject *ancestor = qi_lookup (parent);
        if (!ancestor || qi_builtin (item) >= 0 || qi_builtin (ancestor) >= 0 ||
            g_str_equal (qi_album_uri (item), parent)) return FALSE;
        parent = qi_parent (ancestor);
    }
    return FALSE;
}

static gboolean
qi_album_write (GPtrArray *items)
{
    GVariantBuilder builder;
    g_variant_builder_init (&builder, G_VARIANT_TYPE ("a(sssb)"));
    for (guint i = 0; i < items->len; i++) {
        GtkStringObject *item = items->pdata[i];
        g_variant_builder_add (&builder, "(sssb)", qi_album_uri (item), gtk_string_object_get_string (item),
                               qi_parent (item), g_object_get_data (G_OBJECT (item), "collapsed") != NULL);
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
    qi_album_file = g_file_new_build_filename (dir, "finder-sidebar", NULL);
    /* Leave the legacy file untouched as a migration backup. */
    gboolean legacy = !g_file_query_exists (qi_album_file, NULL);
    g_autoptr(GFile) input = legacy ? g_file_new_build_filename (dir, "finder-albums", NULL)
                                    : g_object_ref (qi_album_file);
    g_autoptr(GError) error = NULL;
    g_autofree char *text = NULL;
    g_autoptr(GPtrArray) items = g_ptr_array_new_with_free_func (g_object_unref);
    if (g_file_load_contents (input, NULL, &text, NULL, legacy ? NULL : &qi_album_etag, &error)) {
        g_autoptr(GVariant) data = g_variant_parse (G_VARIANT_TYPE (legacy ? "a(ss)" : "a(sssb)"), text, NULL, NULL, NULL);
        if (!data) {
            qi_album_invalid = TRUE;
            return;
        }
        GVariantIter iter;
        const char *uri, *name, *parent = "albums";
        gboolean collapsed = FALSE;
        g_autoptr(GHashTable) seen = g_hash_table_new (g_str_hash, g_str_equal);
        g_variant_iter_init (&iter, data);
        while (legacy ? g_variant_iter_next (&iter, "(&s&s)", &uri, &name)
                      : g_variant_iter_next (&iter, "(&s&s&sb)", &uri, &name, &parent, &collapsed)) {
            if ((!g_str_has_prefix (uri, "file:///") &&
                 (legacy || !g_regex_match_simple ("^qi:([0-9]|10)$", uri, 0, 0))) ||
                !*name || !g_hash_table_add (seen, (gpointer) uri)) {
                qi_album_invalid = TRUE;
                return;
            }
            GtkStringObject *item = qi_album_new (uri, name);
            qi_set_parent (item, parent);
            if (collapsed) g_object_set_data (G_OBJECT (item), "collapsed", GINT_TO_POINTER (1));
            g_ptr_array_add (items, item);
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

    } else {
        qi_album_invalid = TRUE;
        return;
    }
    if (legacy) {
        const int order[] = {10,0,1,2,3,4,5,6,7,8,9};
        for (guint i = 0; i < G_N_ELEMENTS (order); i++) {
            g_autofree char *id = g_strdup_printf ("qi:%d", order[i]);
            GtkStringObject *item = qi_album_new (id, id);
            qi_set_parent (item, i < 8 ? "pinned" : "other");
            g_ptr_array_add (items, item);
        }
        qi_album_write (items);
    }
    g_list_store_splice (qi_albums, 0, 0, items->pdata, items->len);
    for (guint i = 0; i < items->len; i++) {
        GtkStringObject *item = items->pdata[i];
        if (!qi_can_place (item, qi_parent (item)))
            qi_set_parent (item, qi_builtin (item) < 0 ? "albums" : "other");
    }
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
    if (replacement && !qi_can_place (replacement, qi_parent (replacement)))
        return qi_label ("Invalid destination", "Destino inválido", "Destino no válido");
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
        if (qi_builtin (item) < 0 && qi_builtin (replacement) < 0 && g_str_equal (key, other))
            return qi_label ("Name already in use", "Este nome já está em uso", "Este nombre ya está en uso");
    }
    if (replacement)
        g_ptr_array_insert (items, MIN (position, items->len), g_object_ref (replacement));
    /* Promote direct children on removal. Undo restores only unchanged children. */
    g_autoptr(GPtrArray) children = g_ptr_array_new_with_free_func (g_object_unref);
    if (old && !replacement) {
        for (guint i = 0; i < items->len; i++) {
            GtkStringObject *child = items->pdata[i];
            if (g_str_equal (qi_parent (child), qi_album_uri (old))) {
                g_ptr_array_add (children, g_object_ref (child));
                qi_set_parent (child, qi_parent (old));
            }
        }
    }
    GPtrArray *restore = !old && replacement ? g_object_get_data (G_OBJECT (replacement), "children") : NULL;
    if (restore) {
        for (guint i = 0; i < restore->len; i++) {
            GtkStringObject *child = restore->pdata[i];
            if (qi_lookup (qi_album_uri (child)) == child &&
                g_str_equal (qi_parent (child), qi_parent (replacement))) {
                g_ptr_array_add (children, g_object_ref (child));
                qi_set_parent (child, qi_album_uri (replacement));
            }
        }
    }
    if (!qi_album_write (items)) {
        for (guint i = 0; i < children->len; i++)
            qi_set_parent (children->pdata[i], old ? qi_album_uri (old) : qi_parent (replacement));
        return qi_label ("Could not save sidebar", "Não foi possível salvar a barra lateral", "No se pudo guardar la barra lateral");
    }
    if (old && !replacement)
        g_object_set_data_full (G_OBJECT (old), "children", g_steal_pointer (&children), (GDestroyNotify) g_ptr_array_unref);
    if (restore) g_object_set_data (G_OBJECT (replacement), "children", NULL);
    g_list_store_splice (qi_albums, 0, count, items->pdata, items->len);
    return NULL;
}

static const char *
qi_move (GtkStringObject *item, const char *parent, guint index)
{
    g_autoptr(GtkStringObject) copy = qi_album_new (qi_album_uri (item), gtk_string_object_get_string (item));
    qi_set_parent (copy, parent);
    g_object_set_data (G_OBJECT (copy), "collapsed", g_object_get_data (G_OBJECT (item), "collapsed"));
    return qi_album_edit (item, copy, index);
}
