// sample.c — test input with a deliberate mix of loads/stores across functions.

#include <stdio.h>

// Parameters land in allocas at -O0, giving stores + loads for each arg use.
int add(int a, int b, int *out) {
    *out = a + b;   // store to *out
    return *out;    // load from *out
}

// Loop body: load arr[i], accumulate into sum (load + store each iteration).
int sum_array(int *arr, int n) {
    int sum = 0;
    for (int i = 0; i < n; i++) {
        sum += arr[i];
    }
    return sum;
}

// Exercises module-level (global) load and store.
static int global_counter = 0;

void increment_global(void) {
    global_counter++;   // load then store
}

int main(void) {
    int arr[5] = {1, 2, 3, 4, 5};
    int result  = 0;

    add(3, 4, &result);
    printf("add result: %d\n", result);

    int total = sum_array(arr, 5);
    printf("sum_array result: %d\n", total);

    for (int i = 0; i < 3; i++)
        increment_global();
    printf("global_counter: %d\n", global_counter);

    return 0;
}
