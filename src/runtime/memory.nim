## Memory Helpers for Cpp2Nim

type
  CxxUniquePtr*[T] {.importcpp: "std::unique_ptr", header: "<memory>".} = object
  CxxSharedPtr*[T] {.importcpp: "std::shared_ptr", header: "<memory>".} = object

proc constructUniquePtr*[T](p: ptr T): CxxUniquePtr[T] {.importcpp: "std::unique_ptr<'0>(@)", header: "<memory>", constructor.}
proc constructSharedPtr*[T](p: ptr T): CxxSharedPtr[T] {.importcpp: "std::shared_ptr<'0>(@)", header: "<memory>", constructor.}

proc get*[T](p: CxxUniquePtr[T]): ptr T {.importcpp: "#.get()", header: "<memory>".}
proc get*[T](p: CxxSharedPtr[T]): ptr T {.importcpp: "#.get()", header: "<memory>".}

proc reset*[T](p: var CxxUniquePtr[T]) {.importcpp: "#.reset()", header: "<memory>".}
proc reset*[T](p: var CxxSharedPtr[T]) {.importcpp: "#.reset()", header: "<memory>".}

# Helper to create objects on the C++ heap and return a unique_ptr
# Use a different pattern for makeUnique to avoid type confusion
proc makeUnique*[T](): CxxUniquePtr[T] {.importcpp: "std::make_unique<'*0>()", header: "<memory>".}
