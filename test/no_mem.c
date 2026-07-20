// no_mem.c — pure arithmetic; the pass must print 0 loads, 0 stores.

int square(int x) { return x * x; }

int cube(int x) { return x * x * x; }

int main(void) { return square(3) + cube(2); }
