import test_project_inheritance

proc test() =
    var d = cpp_Derived()
    d.speak()

    var b: ptr cpp_Base = addr d
    b[].speak()

test()
