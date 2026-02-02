#ifndef INHERITANCE_H
#define INHERITANCE_H
#include <stdio.h>

class Base {
public:
    virtual void speak() { printf("Base speaks\n"); }
    virtual ~Base() {}
};

class Derived : public Base {
public:
    void speak() override { printf("Derived speaks\n"); }
};

#endif
