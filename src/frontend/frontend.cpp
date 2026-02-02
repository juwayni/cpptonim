#include <clang/AST/ASTConsumer.h>
#include <clang/AST/RecursiveASTVisitor.h>
#include <clang/AST/Mangle.h>
#include <clang/Frontend/CompilerInstance.h>
#include <clang/Frontend/FrontendActions.h>
#include <clang/Tooling/Tooling.h>
#include <clang/Tooling/CommonOptionsParser.h>
#include <nlohmann/json.hpp>
#include <iostream>
#include <memory>
#include <string>
#include <vector>
#include <set>

using namespace clang;
using namespace clang::tooling;
using json = nlohmann::json;

static llvm::cl::OptionCategory MyToolCategory("cnim-frontend options");

class CNIMVisitor : public RecursiveASTVisitor<CNIMVisitor> {
public:
  explicit CNIMVisitor(ASTContext *Context) : Context(Context) {}

  bool shouldVisitTemplateInstantiations() const { return true; }

  bool VisitFunctionDecl(FunctionDecl *D) {
    if (!shouldProcess(D)) return true;

    json f;
    f["name"] = D->getNameAsString();

    SourceLocation Loc = D->getLocation();
    PresumedLoc PLoc = Context->getSourceManager().getPresumedLoc(Loc);
    if (PLoc.isValid()) {
        f["file"] = PLoc.getFilename();
    }

    f["qualified_name"] = D->getQualifiedNameAsString();
    f["mangled_name"] = getMangledName(D);
    f["is_definition"] = D->isThisDeclarationADefinition();
    f["return_type"] = D->getReturnType().getAsString();
    f["is_constructor"] = isa<CXXConstructorDecl>(D);
    f["is_destructor"] = isa<CXXDestructorDecl>(D);
    f["is_static"] = D->isStatic();
    f["is_virtual"] = D->isVirtualAsWritten() || D->isPureVirtual();
    if (auto *MD = dyn_cast<CXXMethodDecl>(D)) {
        f["is_method"] = true;
        f["is_virtual"] = MD->isVirtual();
        f["is_pure_virtual"] = MD->isPureVirtual();
        f["class_name"] = MD->getParent()->getNameAsString();

        std::string CQName;
        llvm::raw_string_ostream COS(CQName);
        MD->getParent()->getNameForDiagnostic(COS, Context->getPrintingPolicy(), true);
        f["class_qualified_name"] = CQName;
    } else {
        f["is_method"] = false;
    }

    json params = json::array();
    for (auto *P : D->parameters()) {
        json p;
        p["name"] = P->getNameAsString();
        p["type"] = P->getType().getAsString();
        params.push_back(p);
    }
    f["parameters"] = params;

    // Capture body if available
    if (D->hasBody() && D->isThisDeclarationADefinition()) {
        f["body"] = captureStmt(D->getBody());
    }

    ir["functions"].push_back(f);
    return true;
  }

  json captureStmt(Stmt *S) {
    if (!S) return nullptr;
    json res;
    res["kind"] = S->getStmtClassName();

    if (auto *DS = dyn_cast<DeclStmt>(S)) {
        json decls = json::array();
        for (auto *D : DS->decls()) {
            if (auto *VD = dyn_cast<VarDecl>(D)) {
                json v;
                v["name"] = VD->getNameAsString();
                v["type"] = VD->getType().getAsString();
                if (VD->hasInit()) v["init"] = captureStmt(VD->getInit());
                decls.push_back(v);
            }
        }
        res["decls"] = decls;
    } else if (auto *CS = dyn_cast<CompoundStmt>(S)) {
        json body = json::array();
        for (auto *Child : CS->body()) {
            body.push_back(captureStmt(Child));
        }
        res["body"] = body;
    } else if (auto *RS = dyn_cast<ReturnStmt>(S)) {
        if (RS->getRetValue()) res["value"] = captureStmt(RS->getRetValue());
    } else if (auto *CE = dyn_cast<CallExpr>(S)) {
        res["callee"] = CE->getDirectCallee() ? CE->getDirectCallee()->getQualifiedNameAsString() : "indirect";
        json args = json::array();
        for (auto *Arg : CE->arguments()) {
            args.push_back(captureStmt(Arg));
        }
        res["args"] = args;
    } else if (auto *BO = dyn_cast<BinaryOperator>(S)) {
        res["opcode"] = BO->getOpcodeStr().str();
        res["left"] = captureStmt(BO->getLHS());
        res["right"] = captureStmt(BO->getRHS());
    } else if (auto *DRE = dyn_cast<DeclRefExpr>(S)) {
        res["name"] = DRE->getNameInfo().getName().getAsString();
    } else if (auto *IL = dyn_cast<IntegerLiteral>(S)) {
        res["value"] = IL->getValue().getLimitedValue();
    } else {
        // Fallback for other nodes: try to visit children
        json children = json::array();
        for (auto *Child : S->children()) {
            if (Child) children.push_back(captureStmt(Child));
        }
        if (!children.empty()) res["children"] = children;
    }

    return res;
  }

  bool VisitCXXRecordDecl(CXXRecordDecl *D) {
    if (!shouldProcess(D)) return true;
    if (!D->isCompleteDefinition()) return true;

    json r;
    r["name"] = D->getNameAsString();

    SourceLocation Loc = D->getLocation();
    PresumedLoc PLoc = Context->getSourceManager().getPresumedLoc(Loc);
    if (PLoc.isValid()) {
        r["file"] = PLoc.getFilename();
    }

    r["is_polymorphic"] = D->isPolymorphic();
    r["has_vtable"] = D->isDynamicClass();

    std::string QName;
    llvm::raw_string_ostream OS(QName);
    D->getNameForDiagnostic(OS, Context->getPrintingPolicy(), true);
    r["qualified_name"] = QName;

    json bases = json::array();
    for (const auto &Base : D->bases()) {
        json b;
        b["type"] = Base.getType().getAsString();
        b["is_virtual"] = Base.isVirtual();
        b["access"] = (Base.getAccessSpecifier() == AS_public ? "public" :
                       (Base.getAccessSpecifier() == AS_protected ? "protected" : "private"));
        bases.push_back(b);
    }
    r["bases"] = bases;

    json fields = json::array();
    for (auto *F : D->fields()) {
        json f;
        f["name"] = F->getNameAsString();
        f["type"] = F->getType().getAsString();
        fields.push_back(f);
    }
    r["fields"] = fields;

    json methods = json::array();
    for (auto *M : D->methods()) {
        methods.push_back(M->getQualifiedNameAsString());
    }
    r["methods"] = methods;

    ir["records"].push_back(r);
    return true;
  }

  bool VisitClassTemplateSpecializationDecl(ClassTemplateSpecializationDecl *D) {
    // This captures instantiations like MyClass<int>
    return VisitCXXRecordDecl(D);
  }

  json getIR() { return ir; }

private:
  ASTContext *Context;
  json ir = {{"functions", json::array()}, {"records", json::array()}};

  bool shouldProcess(Decl *D) {
    if (!D) return false;
    SourceLocation Loc = D->getLocation();
    if (Loc.isInvalid()) return false;

    if (Context->getSourceManager().isInSystemHeader(Loc)) return false;

    return true;
  }

  std::string getMangledName(NamedDecl *D) {
    if (auto *FD = dyn_cast<FunctionDecl>(D)) {
        if (FD->isMain()) return "main";
        if (isa<CXXConstructorDecl>(FD) || isa<CXXDestructorDecl>(FD)) {
            return FD->getNameAsString(); // Skip mangling for these for now to avoid crashes
        }
        std::string MangledName;
        llvm::raw_string_ostream Out(MangledName);
        std::unique_ptr<MangleContext> MC(Context->createMangleContext());
        if (MC->shouldMangleDeclName(FD)) {
            MC->mangleName(FD, Out);
        } else {
            Out << FD->getNameAsString();
        }
        return MangledName;
    }
    return D->getNameAsString();
  }
};

static json global_ir = {{"functions", json::array()}, {"records", json::array()}};

class CNIMConsumer : public ASTConsumer {
public:
  void HandleTranslationUnit(ASTContext &Context) override {
    CNIMVisitor Visitor(&Context);
    Visitor.TraverseDecl(Context.getTranslationUnitDecl());

    // Merge into global IR with de-duplication
    static std::set<std::string> seen_symbols;
    json local_ir = Visitor.getIR();
    for (auto& f : local_ir["functions"]) {
        std::string sym = f["qualified_name"].get<std::string>();
        // Add parameter types to sym to distinguish overloads
        for (auto& p : f["parameters"]) {
            sym += ":" + p["type"].get<std::string>();
        }
        if (seen_symbols.find(sym) == seen_symbols.end()) {
            global_ir["functions"].push_back(f);
            seen_symbols.insert(sym);
        }
    }
    for (auto& r : local_ir["records"]) {
        std::string sym = r["qualified_name"].get<std::string>();
        if (seen_symbols.find(sym) == seen_symbols.end()) {
            global_ir["records"].push_back(r);
            seen_symbols.insert(sym);
        }
    }
  }
};

class CNIMAction : public ASTFrontendAction {
public:
  std::unique_ptr<ASTConsumer> CreateASTConsumer(CompilerInstance &CI, llvm::StringRef InFile) override {
    return std::make_unique<CNIMConsumer>();
  }
};

int main(int argc, const char **argv) {
  auto ExpectedParser = CommonOptionsParser::create(argc, argv, MyToolCategory);
  if (!ExpectedParser) {
    llvm::errs() << ExpectedParser.takeError();
    return 1;
  }
  CommonOptionsParser &OptionsParser = ExpectedParser.get();
  ClangTool Tool(OptionsParser.getCompilations(), OptionsParser.getSourcePathList());
  int result = Tool.run(newFrontendActionFactory<CNIMAction>().get());

  std::cerr << "Tool.run returned " << result << std::endl;
  std::cout << global_ir.dump(4) << std::endl;
  return result;
}
