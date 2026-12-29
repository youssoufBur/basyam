#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* window;       // Fenêtre unique : une seule copie des données.
  FlMethodChannel* channel;  // Vers lib/plateforme.dart.
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

static void on_window_destroy(GtkWidget* widget, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  g_clear_object(&self->channel);
  self->window = nullptr;
}

// Les services Android n'existent pas ici : Dart a sa propre solution.
static void on_method_call(FlMethodChannel* channel, FlMethodCall* call,
                           gpointer user_data) {
  fl_method_call_respond_not_implemented(call, nullptr);
}

static void create_window(MyApplication* self) {
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(self)));
  self->window = window;
  gtk_window_set_default_size(window, 1280, 800);
  gtk_window_set_icon_name(window, "basyam");
  gtk_window_set_title(window, "Basyam");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);
  // Disable Impeller to reduce memory usage (use Skia instead)
  fl_dart_project_set_enable_impeller(project, FALSE);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#DFE3F2");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  g_signal_connect(window, "destroy", G_CALLBACK(on_window_destroy), self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "bf.eliteit.basyam/systeme", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, on_method_call,
                                            nullptr, nullptr);
  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->window == nullptr) {
    create_window(self);
  } else {
    gtk_window_present(self->window);
  }
}

static void send(MyApplication* self, const char* method, FlValue* value) {
  if (self->channel != nullptr) {
    fl_method_channel_invoke_method(self->channel, method, value, nullptr,
                                    nullptr, nullptr);
  }
}

// Une seconde ouverture de Basyam (lien d'une autre application, clic droit
// dans le dock) est confiée à la fenêtre existante, dans un nouvel onglet.
static int my_application_on_command_line(GApplication* application,
                                          GApplicationCommandLine* command_line,
                                          gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  my_application_activate(application);

  int argc = 0;
  g_auto(GStrv) argv =
      g_application_command_line_get_arguments(command_line, &argc);
  for (int i = 1; i < argc; i++) {
    if (g_str_has_prefix(argv[i], "https://") ||
        g_str_has_prefix(argv[i], "http://")) {
      g_autoptr(FlValue) url = fl_value_new_string(argv[i]);
      send(self, "nouveauLien", url);
    } else if (g_strcmp0(argv[i], "--new-window") == 0 ||
               g_strcmp0(argv[i], "--private-window") == 0) {
      g_autoptr(FlValue) prive =
          fl_value_new_bool(g_strcmp0(argv[i], "--private-window") == 0);
      send(self, "nouvelOnglet", prive);
    }
  }
  return 0;
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  // If this is a remote instance (not the primary), let GApplication forward
  // the command line to the primary via the "command-line" signal.
  // Returning FALSE allows GApplication's default handling to do the forwarding.
  if (g_application_get_is_remote(application)) {
    *exit_status = 0;
    return FALSE;
  }

  // This is the primary instance: activate it (creates the first window).
  g_application_activate(application);
  *exit_status = 0;
  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->channel);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  g_signal_connect(self, "command-line",
                   G_CALLBACK(my_application_on_command_line), self);
}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                      "application-id", APPLICATION_ID,
                                      "flags", G_APPLICATION_HANDLES_COMMAND_LINE,
                                      nullptr));
}