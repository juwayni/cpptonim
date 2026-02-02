#ifndef EXCEPTIONS_H
#define EXCEPTIONS_H
#include <stdexcept>
#include <string>

inline void throw_error() {
    throw std::runtime_error("C++ error message");
}

#endif
