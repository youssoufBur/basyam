#include <sys/stat.h>

#include "my_application.h"

int main(int argc, char** argv) {
  // Cookies, historique et logos : lisibles par ce compte uniquement.
  umask(077);
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
