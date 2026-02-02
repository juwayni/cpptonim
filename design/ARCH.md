# Cpp2Nim: Maximally Complete C++ to Nim Transpiler

## Goal
To provide a semantically correct translation of C++ projects to Nim, preserving behavior, ABI compatibility, and handling complex features like templates, RAII, and the STL.

## Architecture

### 1. Frontend (Clang-based)
We use Clang's LibTooling to parse C++ code. This ensures we have a full understanding of the C++ semantics, including:
- Macro expansion
- Template instantiation
- Overload resolution
- ADL (Argument Dependent Lookup)
- `constexpr` evaluation

The frontend will produce a **Semantic IR (CNIM-IR)**.

### 2. CNIM-IR (Intermediate Representation)
The IR is a serialized representation of the resolved AST. Key features:
- **Monomorphized Templates**: All template instantiations are explicitly represented.
- **Lowered RAII**: Destructor calls are made explicit in the IR where scopes end.
- **Type Information**: Full ABI-compliant type layouts.
- **Linkage Information**: Mangled names and linkage types.

### 3. Multi-File and Dependency Management
- Each Translation Unit (TU) is processed.
- A global symbol table tracks definitions across TUs.
- Nim modules are generated per TU, with an `import` structure reflecting the C++ includes.

### 4. STL and Runtime Support
- **`std::string`, `std::vector`, etc.**: Bound to the native C++ STL via `importcpp`.
- **Memory Model**: Nim's ARC/ORC manages C++ object lifetimes through `=destroy` hooks.
- **Exceptions**: C++ exceptions are mapped to Nim's exception system (requires compatible backend/ABI).

### 5. Backend (Nim Generator)
- Converts CNIM-IR to Nim source code.
- Uses `emit` or `importcpp` for complex C++ constructs that cannot be expressed directly in Nim.
- Generates Nim wrappers for C++ classes.

## Deliverables
1. **Frontend Tool**: C++ source code using Clang.
2. **IR Specification**: JSON-based format.
3. **Runtime Library**: Nim code for STL bindings.
4. **Generator**: Tool to produce Nim from IR.
