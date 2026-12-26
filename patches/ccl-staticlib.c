/* Static ELF symbol lookup for CCL's fully static Linux builds.
 *
 * The generated external-functions.h is produced by CCL's
 * generate-external-functions immediately before the kernel is built.
 * It contains the external-entry-points referenced by the Lisp image.
 *
 * Static musl has no runtime link-map to search with dlsym(RTLD_DEFAULT).
 * This table supplies those function addresses directly from the final
 * executable's symbol references. Dynamic library loading is unavailable
 * in this build by design.
 */
typedef struct {
  char *name;
  void *(*func)();
} external_function;

#define NULL ((void *)0)
#include "external-functions.h"

static int
string_compare(const char *a, const char *b)
{
  char ch;

  while ((ch = *a++)) {
    if (*b++ != ch) {
      return 1;
    }
  }
  return !!*b;
}

void *
dlsym(void *handle, const char *name)
{
  external_function *p;

  (void)handle;
  if (name == NULL) {
    return NULL;
  }
  for (p = external_functions; p->name != NULL; p++) {
    if (!string_compare(name, p->name)) {
      return (void *)p->func;
    }
  }
  return NULL;
}

void *
dlopen(const char *path, int mode)
{
  (void)path;
  (void)mode;
  return NULL;
}

char *
dlerror(void)
{
  return "No shared library support in static CCL";
}

int
dlclose(void *handle)
{
  (void)handle;
  return -1;
}
