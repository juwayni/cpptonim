#ifndef MYCLASS_H
#define MYCLASS_H
#include <stdio.h>

template <typename T>
class MyClass {
public:
    MyClass() : value(0) {}
    MyClass(T val) : value(val) {}
    ~MyClass() {
        printf("C++ Destructor for value %d\n", (int)value);
    }
    T get() { return value; }
private:
    T value;
};
#endif
