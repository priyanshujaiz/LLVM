// recursive.c — recursive function; pass must not double-count or loop.

int factorial(int n) {
    if (n <= 1) return 1;
    return n * factorial(n - 1);
}

int main(void) { return factorial(5); }
