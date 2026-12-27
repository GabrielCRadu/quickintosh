/* A pointer preview never owns an explicitly opened sidebar. */
typedef struct {
    AdwOverlaySplitView *split;
    guint timer;
    gboolean preview;
} QiSidebarPeek;

static void
qi_peek_cancel (QiSidebarPeek *peek)
{
    g_clear_handle_id (&peek->timer, g_source_remove);
}

static void
qi_peek_free (gpointer data)
{
    qi_peek_cancel (data);
    g_free (data);
}

static void
qi_peek_reset (QiSidebarPeek *peek)
{
    qi_peek_cancel (peek);
    peek->preview = FALSE;
}

static gboolean
qi_peek_fire (gpointer data)
{
    QiSidebarPeek *peek = data;
    gboolean opening = !peek->preview;
    peek->timer = 0;
    if (!gtk_widget_get_mapped (GTK_WIDGET (peek->split)))
        return G_SOURCE_REMOVE;
    adw_overlay_split_view_set_show_sidebar (peek->split, opening);
    /* notify::show-sidebar clears ownership for manual changes. */
    peek->preview = opening;
    return G_SOURCE_REMOVE;
}

static void
qi_peek_schedule (QiSidebarPeek *peek, gboolean wanted)
{
    if (!wanted)
        qi_peek_cancel (peek);
    else if (!peek->timer)
        peek->timer = g_timeout_add (peek->preview ? 300 : 180, qi_peek_fire, peek);
}

static void
qi_peek_motion (GtkEventControllerMotion *motion, double x, double y, QiSidebarPeek *peek)
{
    GdkModifierType state = gtk_event_controller_get_current_event_state (GTK_EVENT_CONTROLLER (motion));
    GtkWidget *panel = adw_overlay_split_view_get_sidebar (peek->split);
    if (state & (GDK_BUTTON1_MASK | GDK_BUTTON2_MASK | GDK_BUTTON3_MASK))
        qi_peek_cancel (peek);
    else if (peek->preview)
        qi_peek_schedule (peek, x > gtk_widget_get_width (panel) + 16);
    else
        qi_peek_schedule (peek, x >= 0 && x <= 12 && y > 8 &&
                          !adw_overlay_split_view_get_show_sidebar (peek->split));
}

static void
qi_peek_leave (QiSidebarPeek *peek)
{
    qi_peek_schedule (peek, peek->preview);
}

static void
qi_peek_unmap (QiSidebarPeek *peek)
{
    qi_peek_cancel (peek);
    if (peek->preview)
        adw_overlay_split_view_set_show_sidebar (peek->split, FALSE);
}

static void
qi_sidebar_peek (AdwOverlaySplitView *split)
{
    QiSidebarPeek *peek = g_new0 (QiSidebarPeek, 1);
    GtkEventController *motion = gtk_event_controller_motion_new ();
    peek->split = split;
    g_object_set_data_full (G_OBJECT (split), "qi-sidebar-peek", peek, qi_peek_free);
    g_signal_connect_swapped (split, "notify::show-sidebar", G_CALLBACK (qi_peek_reset), peek);
    g_signal_connect_swapped (split, "notify::collapsed", G_CALLBACK (qi_peek_reset), peek);
    g_signal_connect_swapped (split, "unmap", G_CALLBACK (qi_peek_unmap), peek);
    gtk_event_controller_set_propagation_phase (motion, GTK_PHASE_CAPTURE);
    g_signal_connect (motion, "motion", G_CALLBACK (qi_peek_motion), peek);
    g_signal_connect (motion, "enter", G_CALLBACK (qi_peek_motion), peek);
    g_signal_connect_swapped (motion, "leave", G_CALLBACK (qi_peek_leave), peek);
    gtk_widget_add_controller (GTK_WIDGET (split), motion);
}
