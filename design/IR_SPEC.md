# CNIM-IR Specification

The CNIM-IR is a JSON-based format that captures the semantic meaning of C++ code after Clang's analysis.

## Core Entities

### 1. TranslationUnit
- `source_file`: Path to the original `.cpp`.
- `definitions`: List of declarations (functions, classes, variables).

### 2. Type
- `kind`: `Builtin`, `Pointer`, `Reference`, `Record`, `Enum`, `TemplateInstantiation`.
- `name`: Fully qualified name.
- `mangled_name`: ABI-compliant name.
- `size`, `alignment`: ABI layout info.

### 3. Record (Class/Struct)
- `bases`: List of base classes (including virtuality).
- `fields`: List of members with offsets.
- `methods`: List of member functions (virtual, static, etc.).
- `destructor`: Reference to the destructor function.

### 4. Function
- `name`: Mangled name.
- `params`: List of parameters with types.
- `return_type`: Type.
- `body`: List of statements (Lowered).
- `is_inline`, `is_constexpr`, `is_noexcept`.

### 5. Statement
Lowered from C++ AST to a simpler set:
- `DeclStmt`: Variable declaration.
- `CallExpr`: Function call (including virtual calls).
- `AssignExpr`.
- `ReturnStmt`.
- `IfStmt`, `ForStmt`, `WhileStmt`.
- `TryStmt`, `CatchStmt`.
- `RAIIScope`: A block that has an associated destructor call for variables declared within.

## Template Handling
Templates are NOT present in the IR as generic entities. Instead, the IR contains **every instantiation** used in the project.
For example, if `std::vector<int>` and `std::vector<float>` are used, the IR will contain two separate `Record` definitions.

## RAII Lowering
The frontend is responsible for identifying where destructors must be called.
The IR will contain explicit `CallExpr` to destructors at the end of `RAIIScope` or before `ReturnStmt`.
