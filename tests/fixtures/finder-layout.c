#include <gtk/gtk.h>
#include <stdio.h>
#include <unistd.h>
#include <string.h>
static int ticks;
static GtkWidget *window;
static void visit(GtkWidget *w,FILE *f,int depth){
 const char *type=G_OBJECT_TYPE_NAME(w);char **classes=gtk_widget_get_css_classes(w);graphene_rect_t b=GRAPHENE_RECT_INIT(0,0,0,0);gboolean measured=gtk_widget_compute_bounds(w,window,&b);(void)measured;
 fprintf(f,"%*s%s %.1f %.1f %.1f %.1f visible=%d",depth,"",type,b.origin.x,b.origin.y,b.size.width,b.size.height,gtk_widget_get_visible(w));
 for(char **c=classes;*c;c++)fprintf(f," .%s",*c);g_strfreev(classes);
 if(GTK_IS_LABEL(w) && gtk_widget_get_mapped(w) && gtk_widget_get_ancestor(w,GTK_TYPE_GRID_VIEW))
  fprintf(f," grid-label=%s",gtk_label_get_text(GTK_LABEL(w)));
 if(GTK_IS_BUTTON(w))fprintf(f," action=%s",gtk_actionable_get_action_name(GTK_ACTIONABLE(w)));
 fprintf(f," mapped=%d",gtk_widget_get_mapped(w));fprintf(f," state=%u\n",gtk_widget_get_state_flags(w));
 for(GtkWidget *c=gtk_widget_get_first_child(w);c;c=gtk_widget_get_next_sibling(c))visit(c,f,depth+1);
}
static GtkWidget *find(GtkWidget *w,const char *kind,const char *action){
 if((!kind || !strcmp(G_OBJECT_TYPE_NAME(w),kind)) && (!action || (GTK_IS_ACTIONABLE(w) && !g_strcmp0(gtk_actionable_get_action_name(GTK_ACTIONABLE(w)),action))))return w;
 for(GtkWidget *c=gtk_widget_get_first_child(w);c;c=gtk_widget_get_next_sibling(c)){GtkWidget *hit=find(c,kind,action);if(hit)return hit;}return NULL;
}
static GtkWidget *by_class(GtkWidget *w, const char *name){
 if(gtk_widget_has_css_class(w,name))return w;
 for(GtkWidget *c=gtk_widget_get_first_child(w);c;c=gtk_widget_get_next_sibling(c)){
  GtkWidget *hit=by_class(c,name);if(hit)return hit;
 }
 return NULL;
}
static void command(void){
 char *path=g_strconcat(g_getenv("QI_LAYOUT_DUMP"),".command",NULL),*text=NULL;
 if(g_file_get_contents(path,&text,NULL,NULL)){unlink(path);
  if(!strncmp(text,"album-",6)){
   GtkWidget *list=by_class(window,"qi-album-list");
   GtkWidget *open=list?by_class(list,"qi-album"):NULL;

   const char *op=text+6;
   if(!strcmp(op,"pictures")){
    GtkListBoxRow *pictures=gtk_list_box_get_row_at_index(GTK_LIST_BOX(list),3);
    if(pictures)gtk_widget_activate_action(gtk_list_box_row_get_child(pictures),"album.run","s","open");
   }else if(!strcmp(op,"browse")){
    g_autofree char *path=g_build_filename(g_get_home_dir(),"Desktop",NULL);
    g_autofree char *uri=g_filename_to_uri(path,NULL,NULL);
    gtk_widget_activate_action(window,"slot.open-location","s",uri);
   }else if(!strcmp(op,"add")){
    gtk_widget_activate_action(window,"view.select-all",NULL);
    gtk_widget_activate_action(window,"view.qi-add-album",NULL);
   }else if(!strcmp(op,"undo")){
    GtkWidget *toast=find(window,"AdwToastWidget",NULL);
    GtkWidget *button=toast?by_class(toast,"text-button"):NULL;
    if(button)gtk_widget_activate(button);
   }else if(open){
    if(!strcmp(op,"save") || !strcmp(op,"blank")){
     GtkWidget *entry=find(list,"GtkEntry",NULL);
     if(entry){
      gtk_editable_set_text(GTK_EDITABLE(entry),!strcmp(op,"blank")?"   ":"Teste de álbum");
      g_signal_emit_by_name(entry,"activate");
     }
    }else gtk_widget_activate_action(open,"album.run","s",op);
   }
  }
  if(!strcmp(text,"gallery") || !strcmp(text,"list") || !strcmp(text,"grid"))
   gtk_widget_activate_action(window,"view.qi-mode","s",text);
  if(!strcmp(text,"months") || !strcmp(text,"years") || !strcmp(text,"all")){
   GtkWidget *view=find(window,"NautilusFilesView",NULL);
   GtkWidget *periods=view?by_class(view,"qi-periods"):NULL;
   if(periods){
    GtkWidget *button=gtk_widget_get_first_child(periods);
    int n=!strcmp(text,"years") ? 0 : !strcmp(text,"months") ? 1 : 2;
    while(n-- && button)button=gtk_widget_get_next_sibling(button);
    if(GTK_IS_TOGGLE_BUTTON(button))gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(button),TRUE);
   }
  }
  if(!strncmp(text,"section-",8)){
   GtkWidget *list=by_class(window,"qi-shortcuts");
   if(list)for(GtkWidget *r=gtk_widget_get_first_child(list);r;r=gtk_widget_get_next_sibling(r)){
    GtkWidget *box=gtk_list_box_row_get_child(GTK_LIST_BOX_ROW(r));
    if(GPOINTER_TO_INT(g_object_get_data(G_OBJECT(box),"section"))==atoi(text+8)+1){
     gtk_widget_activate_action(box,"album.run","s","open");break;
    }
   }
  }
  if(!strcmp(text,"edit-location")){
   GtkWidget *current=by_class(window,"current-dir");
   if(current && gtk_widget_is_sensitive(current))gtk_widget_activate(current);
  }
  if(!strcmp(text,"search-gallery"))gtk_widget_activate_action(window,"slot.search-visible",NULL);
  if(!strcmp(text,"menu")){GtkWidget *controls=find(window,"NautilusViewControls",NULL),*button=controls?find(controls,"GtkMenuButton",NULL):NULL;if(button)gtk_menu_button_popup(GTK_MENU_BUTTON(button));}
  if(!strcmp(text,"closemenu")){GtkWidget *controls=find(window,"NautilusViewControls",NULL),*popover=controls?find(controls,"GtkPopoverMenu",NULL):NULL;if(popover)gtk_popover_popdown(GTK_POPOVER(popover));}
  if(!strcmp(text,"drop")){GtkWidget *view=find(window,"NautilusGridView",NULL);if(view)gtk_widget_set_state_flags(view,GTK_STATE_FLAG_DROP_ACTIVE,FALSE);}
  if(!strcmp(text,"scroll-top")){
   GtkWidget *view=find(window,"NautilusGridView",NULL),*scroller=view?find(view,"GtkScrolledWindow",NULL):NULL;
   if(scroller){GtkAdjustment *a=gtk_scrolled_window_get_vadjustment(GTK_SCROLLED_WINDOW(scroller));gtk_adjustment_set_value(a,gtk_adjustment_get_lower(a));}
  }
  if(!strcmp(text,"select-scroll")){
   GtkWidget *grid=find(window,"GtkGridView",NULL),*view=find(window,"NautilusGridView",NULL);
   if(grid){gtk_widget_grab_focus(grid);gtk_selection_model_select_item(gtk_grid_view_get_model(GTK_GRID_VIEW(grid)),0,TRUE);}
   GtkWidget *scroller=view?find(view,"GtkScrolledWindow",NULL):NULL;
   if(scroller){GtkAdjustment *a=gtk_scrolled_window_get_vadjustment(GTK_SCROLLED_WINDOW(scroller));gtk_adjustment_set_value(a,gtk_adjustment_get_upper(a)-gtk_adjustment_get_page_size(a));}
  }
  if(!strcmp(text,"undrop")){GtkWidget *view=find(window,"NautilusGridView",NULL);if(view)gtk_widget_unset_state_flags(view,GTK_STATE_FLAG_DROP_ACTIVE);}
  if(!strcmp(text,"plus") || !strcmp(text,"minus")){GtkWidget *button=find(window,"GtkButton",!strcmp(text,"plus")?"view.zoom-in":"view.zoom-out");if(button)g_signal_emit_by_name(button,"clicked");}
  if(!strcmp(text,"frame")){
   GdkPaintable *paintable=gtk_widget_paintable_new(window);
   GtkSnapshot *snapshot=gtk_snapshot_new();
   int width=gtk_widget_get_width(window),height=gtk_widget_get_height(window);
   gdk_paintable_snapshot(paintable,GDK_SNAPSHOT(snapshot),width,height);
   GskRenderNode *node=gtk_snapshot_free_to_node(snapshot);
   if(node){
    graphene_rect_t viewport=GRAPHENE_RECT_INIT(0,0,width,height);
    GdkTexture *texture=gsk_renderer_render_texture(gtk_native_get_renderer(GTK_NATIVE(window)),node,&viewport);
    if(texture){char *name=g_strconcat(g_getenv("QI_LAYOUT_DUMP"),".png",NULL);gdk_texture_save_to_png(texture,name);g_free(name);g_object_unref(texture);}
    gsk_render_node_unref(node);
   }
   g_object_unref(paintable);
  }
  g_free(text);
 }g_free(path);
}
static gboolean probe(gpointer unused){
 (void)unused;ticks++;
 GListModel *windows=gtk_window_get_toplevels();
 for(guint i=0;i<g_list_model_get_n_items(windows);i++){
  GtkWidget *w=g_list_model_get_item(windows,i);
  if(!strcmp(G_OBJECT_TYPE_NAME(w),"NautilusWindow")){window=w;command();char *next=g_strconcat(g_getenv("QI_LAYOUT_DUMP"),".next",NULL);FILE *f=fopen(next,"w");if(f){fprintf(f,"GSK_DEBUG=%s parent-marker=%s\n",g_getenv("GSK_DEBUG")?g_getenv("GSK_DEBUG"):"<unset>",g_getenv("QUICKINTOSH_FINDER_PARENT_GSK_DEBUG")?"present":"absent");visit(w,f,0);fclose(f);rename(next,g_getenv("QI_LAYOUT_DUMP"));}g_free(next);g_object_unref(w);break;}
  g_object_unref(w);
 }
 return ticks<400 ? G_SOURCE_CONTINUE:G_SOURCE_REMOVE;
}
__attribute__((constructor)) static void init(void){char exe[4096];ssize_t n=readlink("/proc/self/exe",exe,sizeof(exe)-1);if(n<0)return;exe[n]=0;if(strstr(exe,".nautilus-wrapped"))g_timeout_add(500,probe,NULL);}
