# Cpp2Nim Prototype Makefile

LLVM_CONFIG ?= llvm-config-18
CXX ?= g++
NIM ?= nim

all: test

LLVM_LIB_DIR = $(shell $(LLVM_CONFIG) --libdir)

cnim-frontend: src/frontend/frontend.cpp
	$(CXX) -O3 $< -L$(LLVM_LIB_DIR) -Wl,-rpath,$(LLVM_LIB_DIR) \
		$$($(LLVM_CONFIG) --cxxflags --ldflags --libs) -lclang-cpp -o $@

test_project/test.o: test_project/test.cpp test_project/myclass.h
	$(CXX) -c $< -I. -o $@

test_project_myclass.nim: cnim-frontend test_project/test.cpp
	./cnim-frontend test_project/test.cpp -- -I. 2>/dev/null | $(NIM) c -r src/backend/codegen.nim

test_nim: test_project_myclass.nim test_project/main.nim test_project/test.o
	$(NIM) cpp -o:$@ --passL:"test_project/test.o" --path:. test_project/main.nim

test: test_nim
	./test_nim
