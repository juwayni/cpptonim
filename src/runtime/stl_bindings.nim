## STL Bindings for Cpp2Nim

type
  CxxString* {.importcpp: "std::string", header: "<string>".} = object
  CxxVector*[T] {.importcpp: "std::vector", header: "<vector>".} = object

proc constructCxxString*(): CxxString {.importcpp: "std::string()", header: "<string>", constructor.}
proc constructCxxString*(s: cstring): CxxString {.importcpp: "std::string(@)", header: "<string>", constructor.}
proc c_str*(s: CxxString): cstring {.importcpp: "#.c_str()", header: "<string>".}
proc size*(s: CxxString): csize_t {.importcpp: "#.size()", header: "<string>".}

proc constructCxxVector*[T](): CxxVector[T] {.importcpp: "std::vector<'0>()", header: "<vector>", constructor.}
proc push_back*[T](v: var CxxVector[T], val: T) {.importcpp: "#.push_back(@)", header: "<vector>".}
proc size*[T](v: CxxVector[T]): csize_t {.importcpp: "#.size()", header: "<vector>".}
proc `[]`*[T](v: CxxVector[T], i: csize_t): var T {.importcpp: "#[@]", header: "<vector>".}

type
  CxxMap*[K, V] {.importcpp: "std::map", header: "<map>".} = object

proc constructCxxMap*[K, V](): CxxMap[K, V] {.importcpp: "std::map<'0, '1>()", header: "<map>", constructor.}
proc `[]=`*[K, V](m: var CxxMap[K, V], key: K, val: V) {.importcpp: "#[#] = #", header: "<map>".}
proc `[]`*[K, V](m: var CxxMap[K, V], key: K): var V {.importcpp: "#[#]", header: "<map>".}
proc size*[K, V](m: CxxMap[K, V]): csize_t {.importcpp: "#.size()", header: "<map>".}

type
  CxxException* {.importcpp: "std::exception", header: "<exception>".} = object

proc what*(e: CxxException): cstring {.importcpp: "#.what()", header: "<exception>".}
