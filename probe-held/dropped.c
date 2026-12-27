#include <CoreServices/CoreServices.h>
#include <sys/stat.h>
#include <stdio.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/wait.h>
static long batches, dropped, same; static struct timespec last; static off_t size; static volatile int hold = 0;
static void cb(ConstFSEventStreamRef s, void *i, size_t n, void *p, const FSEventStreamEventFlags *f, const FSEventStreamEventId *d) {
  char **paths = p; batches++;
  for (size_t k = 0; k < n; k++) if (f[k] & 1) {
    struct stat st; int ok = stat(paths[k], &st) == 0; dropped++;
    int old = ok && dropped > 1 && st.st_mtimespec.tv_sec == last.tv_sec && st.st_mtimespec.tv_nsec == last.tv_nsec && st.st_size == size;
    same += old; last = st.st_mtimespec; size = st.st_size;
    if (dropped <= 3) printf("row: dropped batch %ld: flags 0x%x, path %s, %zu events in the batch, folder looks the same as last time: %s\n", dropped, f[k], paths[k], n, old ? "yes" : "no");
  }
  if (hold) usleep(300000);
}
int main(int c, char **v) {
  CFStringRef path = CFStringCreateWithCString(0, v[1], kCFStringEncodingUTF8); CFArrayRef a = CFArrayCreate(0, (const void **)&path, 1, &kCFTypeArrayCallBacks);
  FSEventStreamRef s = FSEventStreamCreate(0, cb, 0, a, kFSEventStreamEventIdSinceNow, 0.05, 0x02 | 0x04 | 0x10);
  FSEventStreamSetDispatchQueue(s, dispatch_queue_create("probe", 0)); FSEventStreamStart(s); sleep(1);
  struct { const char *what, *where; int slow, seconds; } phases[] = {{"in the folder, slow receiver", "w", 1, 40}, {"in the folder, fast receiver", "w", 0, 25}, {"elsewhere on the disk, fast receiver", "other", 0, 25}};
  for (int f = 0; f < 3; f++) {
    long b = batches, d = dropped, o = same, made = 0; char name[1200]; hold = phases[f].slow;
    for (int k = 0; k < 50; k++) { snprintf(name, sizeof name, "%s/../%s/deep/%d", v[1], phases[f].where, k); mkdir(name, 0755); }
    pid_t kids[6]; for (int w = 0; w < 6; w++) if (!(kids[w] = fork())) { time_t end = time(0) + phases[f].seconds; long m = 0;
      while (time(0) < end) for (int k = 0; k < 500; k++, m++) { snprintf(name, sizeof name, "%s/../%s/deep/%ld/%d-%ld.nns", v[1], phases[f].where, m % 50, w, m % 20000); int h = open(name, O_CREAT | O_WRONLY | O_TRUNC, 0644); if (h >= 0) { write(h, "x", 1); close(h); } }
      char out[1200]; snprintf(out, sizeof out, "%s/../made-%d-%d", v[1], f, w); FILE *o = fopen(out, "w"); fprintf(o, "%ld", m); fclose(o); _exit(0); }
    for (int w = 0; w < 6; w++) { int st; waitpid(kids[w], &st, 0); char in[1200]; snprintf(in, sizeof in, "%s/../made-%d-%d", v[1], f, w); FILE *q = fopen(in, "r"); long m = 0; if (q) { fscanf(q, "%ld", &m); fclose(q); } made += m; }
    hold = 0; sleep(6);
    printf("row: %s, %d s: %ld writes, %ld batches, %ld reports with the flag, %ld of them for a folder that looks the same as before\n", phases[f].what, phases[f].seconds, made, batches - b, dropped - d, same - o); fflush(stdout);
  }
  FSEventStreamStop(s); return 0;
}
