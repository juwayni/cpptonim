import json, strformat, os, strutils, sets, tables, parseopt

proc toNimType(cppType: string): string =
  case cppType:
  of "int": return "cint"
  of "float": return "cfloat"
  of "double": return "cdouble"
  of "void": return "void"
  of "bool": return "bool"
  of "char": return "char"
  of "std::string", "std::__cxx11::basic_string<char>": return "CxxString"
  else:
    if cppType.startsWith("std::vector<") or cppType.startsWith("vector<"):
        return "CxxVector"
    if cppType.endsWith("*"):
      return "ptr " & toNimType(cppType[0..^2].strip())
    if cppType.contains(" "):
        if cppType == "unsigned int": return "cuint"
        if cppType == "long long": return "clonglong"

    var res = cppType.replace("<", "_").replace(">", "_").replace(":", "_").replace(" ", "_").replace(",", "_")
    while res.contains("__"): res = res.replace("__", "_")
    if res.endsWith("_"): res = res[0..^2]
    if res.startsWith("_"): res = res[1..^1]
    return "cpp_" & res

proc getModuleName(filePath: string): string =
    if filePath == "": return "global_module"
    var name = filePath
    let currentDir = getCurrentDir() & "/"
    if name.startsWith(currentDir): name = name[currentDir.len..^1]
    elif name.startsWith("/app/"): name = name[5..^1]
    return name.replace(".h", "").replace(".cpp", "").replace("/", "_").replace(".", "_")

proc transpileStmt(node: JsonNode): string =
    if node.kind == JNull: return ""
    let kind = node["kind"].getStr()
    case kind:
    of "CompoundStmt":
        var res = ""
        for s in node["body"]:
            let line = transpileStmt(s)
            if line != "":
                res.add("  " & line & "\n")
        return res
    of "ReturnStmt":
        if node.hasKey("value"):
            return "return " & transpileStmt(node["value"])
        else:
            return "return"
    of "BinaryOperator":
        return transpileStmt(node["left"]) & " " & node["opcode"].getStr() & " " & transpileStmt(node["right"])
    of "DeclRefExpr":
        return node["name"].getStr()
    of "IntegerLiteral":
        return $node["value"].getBiggestInt()
    of "ImplicitCastExpr", "ExprWithCleanups", "FullExpr":
        if node.hasKey("children") and node["children"].len > 0:
            return transpileStmt(node["children"][0])
    else:
        return "# Unhandled: " & kind

proc generateNimModules(irJson: string, pureNim: bool = false) =
  let ir = parseJson(irJson)

  var modRecords = initTable[string, seq[JsonNode]]()
  var modFunctions = initTable[string, seq[JsonNode]]()
  var modHeaders = initTable[string, HashSet[string]]()

  for record in ir["records"]:
    let file = if record.hasKey("file"): record["file"].getStr() else: "unknown.h"
    let m = getModuleName(file)
    if not modRecords.hasKey(m): modRecords[m] = @[]
    modRecords[m].add(record)
    if not modHeaders.hasKey(m): modHeaders[m] = initHashSet[string]()
    modHeaders[m].incl(file)

  for f in ir["functions"]:
    let file = if f.hasKey("file"): f["file"].getStr() else: "unknown.h"
    let m = getModuleName(file)
    if not modFunctions.hasKey(m): modFunctions[m] = @[]
    modFunctions[m].add(f)
    if not modHeaders.hasKey(m): modHeaders[m] = initHashSet[string]()
    modHeaders[m].incl(file)

  var typeToModule = initTable[string, string]()
  for m, records in modRecords.pairs:
    for r in records:
        typeToModule[toNimType(r["qualified_name"].getStr())] = m

  for mName in modHeaders.keys:
    let modName = mName # Capture local copy
    if fileExists(modName & ".nim"): removeFile(modName & ".nim")

    var output = &"{{.passC: \"-I.\".}}\n"
    var deps = initHashSet[string]()

    proc addDep(cppType: string) =
        let nimT = toNimType(cppType)
        if typeToModule.hasKey(nimT) and typeToModule[nimT] != modName:
            deps.incl(typeToModule[nimT])

    let records = if modRecords.hasKey(modName): modRecords[modName] else: @[]
    for r in records:
        for b in r["bases"]: addDep(b["type"].getStr())
        for f in r["fields"]: addDep(f["type"].getStr())

    let functions = if modFunctions.hasKey(modName): modFunctions[modName] else: @[]
    for f in functions:
        addDep(f["return_type"].getStr())
        for p in f["parameters"]: addDep(p["type"].getStr())

    for dep in deps: output.add(&"import {dep}\n")
    if output.contains("CxxString") or output.contains("CxxVector"): output.add("import stl_bindings\n")
    output.add("\n")

    var seenTypes = initHashSet[string]()
    var seenProcs = initHashSet[string]()

    for record in records:
        let qualName = record["qualified_name"].getStr()
        if qualName.contains("<T>") or qualName == "T": continue
        let header = if record.hasKey("file"): record["file"].getStr() else: "unknown.h"
        let nimName = toNimType(qualName)
        if seenTypes.contains(nimName): continue
        seenTypes.incl(nimName)

        var baseStr = "object"
        if record["bases"].len > 0:
            let firstBase = record["bases"][0]["type"].getStr()
            baseStr = "object of " & toNimType(firstBase)

        output.add(&"type {nimName}* {{.importcpp: \"{qualName}\", header: \"{header}\", inheritable.}} = {baseStr}\n")
        for field in record["fields"]:
            let fName = field["name"].getStr()
            let fType = field["type"].getStr()
            if fType == "T": continue
            output.add(&"  {fName}*: {toNimType(fType)}\n")
        output.add("\n")

        let baseName = record["name"].getStr()
        output.add(&"proc cxx_destruct*(this: var {nimName}) {{.importcpp: \"#.~{baseName}()\", header: \"{header}\".}}\n")
        output.add(&"proc `=destroy`*(this: var {nimName}) =\n")
        output.add(&"  this.cxx_destruct()\n\n")

    for f in functions:
            let name = f["name"].getStr()
            let qualName = f["qualified_name"].getStr()
            let mangledName = f["mangled_name"].getStr()
            let retType = toNimType(f["return_type"].getStr())
            let isConstructor = f["is_constructor"].getBool()
            let isDestructor = f["is_destructor"].getBool()
            let isMethod = f["is_method"].getBool()
            let header = if f.hasKey("file"): f["file"].getStr() else: "unknown.h"

            if qualName.contains("<T>") or retType.contains("cpp_T"): continue

            var params = newSeq[string]()
            var idx = 0
            for p in f["parameters"]:
                let pName = if p["name"].getStr() == "": &"arg{idx}" else: p["name"].getStr()
                let pType = p["type"].getStr()
                if pType == "T": continue
                params.add(&"{pName}: {toNimType(pType)}")
                inc idx

            if params.len != f["parameters"].len: continue
            let paramsStr = params.join(", ")
            let procId = mangledName & paramsStr
            if seenProcs.contains(procId): continue
            seenProcs.incl(procId)

            if isConstructor:
                let className = f["class_qualified_name"].getStr()
                let nimClassName = toNimType(className)
                output.add(&"proc init{nimClassName}*({paramsStr}): {nimClassName} {{.importcpp: \"{className}(@)\", header: \"{header}\", constructor.}}\n")
            elif isDestructor: continue
            elif isMethod:
                let className = f["class_qualified_name"].getStr()
                let nimClassName = toNimType(className)
                let methodName = if name.contains("<"): name.split("<")[0] else: name
                if params.len > 0: output.add(&"proc {methodName}*(this: var {nimClassName}, {paramsStr}): {retType} {{.importcpp: \"#. {name}(@)\", header: \"{header}\".}}\n")
                else: output.add(&"proc {methodName}*(this: var {nimClassName}): {retType} {{.importcpp: \"#. {name}()\", header: \"{header}\".}}\n")
            else:
                if pureNim and f.hasKey("body"):
                    output.add(&"proc {name}*({paramsStr}): {retType} =\n")
                    output.add(transpileStmt(f["body"]))
                    output.add("\n")
                else: output.add(&"proc {name}*({paramsStr}): {retType} {{.importcpp: \"{qualName}\", header: \"{header}\".}}\n")

    writeFile(modName & ".nim", output)
    stderr.writeLine "Generated " & modName & ".nim"

if isMainModule:
  var pureNim = false
  var p = initOptParser()
  while true:
    p.next()
    case p.kind
    of cmdEnd: break
    of cmdLongOption, cmdShortOption:
        if p.key == "pure": pureNim = true
    of cmdArgument: discard
  let ir = readAll(stdin)
  generateNimModules(ir, pureNim)
