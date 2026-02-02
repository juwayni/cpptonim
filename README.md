# Cpp2Nim: Maximally Complete C++ to Nim Transpiler

## Overview
Cpp2Nim is a research-grade transpiler designed to convert real-world C++ projects into semantically correct Nim code. It leverages the Clang frontend for deep semantic understanding and generates Nim code that preserves C++ behavior, including templates, RAII, and inheritance.

## Features
- **Semantic IR**: Uses Clang's LibTooling to capture fully instantiated templates and resolved symbols.
- **Monomorphization**: Every C++ template instantiation is mapped to a unique Nim type to ensure exact ABI matching.
- **RAII Integration**: Automatically generates Nim `=destroy` hooks that call C++ destructors, ensuring deterministic cleanup.
- **Inheritance & Polymorphism**: Maps C++ single inheritance to Nim's object inheritance and supports virtual method dispatch.
- **STL Support**: Provides semantically correct bindings for `std::string`, `std::vector`, and `std::map`.
- **Modular Output**: Generates a Nim module structure that reflects the C++ project's dependency graph.
- **Transpilation Modes**:
    - **Hybrid Mode**: Uses `importcpp` to bind to existing C++ code (for performance and ABI compatibility).
    - **Pure Nim Mode**: Transpiles C++ logic (function bodies) into equivalent Nim code.

## Architecture
1. **Frontend (`cnim-frontend`)**: A C++ tool built with Clang LibTooling. It parses the project (supporting `compile_commands.json`), resolves all symbols, and emits a rich JSON-based Intermediate Representation (CNIM-IR).
2. **Backend (`codegen.nim`)**: A Nim tool that processes the IR and generates modular Nim source files. It handles type mapping, dependency analysis, and RAII hook generation.
3. **Runtime (`src/runtime`)**: A set of Nim modules providing the necessary glue for STL types and memory management helpers.

## Usage
### Build the Frontend
```bash
make cnim-frontend
```

### Transpile a Project
```bash
./cnim-frontend -p <build-path> <source-files> | nim c -r src/backend/codegen.nim [--pure]
```

## Limitations
- **Multiple Inheritance**: Currently only supports single inheritance mapping to Nim's `object of`.
- **Complex Macros**: While macros are expanded by Clang, the tool does not yet reconstruct complex macro-based DSLs in Nim.
- **Exception Mapping**: Basic `std::exception` catching is supported, but custom exception hierarchies require further mapping.
