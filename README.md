# RTLzz Linux CLI

RTLzz is a command-line tool that lowers restricted VUL-style C++ combinational
logic into Predicate IR and `OutputExpressionMap`. It deliberately stops before
Verilog/SystemVerilog generation.

## What Is Included

- `src/`: CLI and lowering pipeline source.
- `tests/`: unit tests, libclang e2e tests, and fixtures.
- `scripts/`: Linux-first build, test, and run scripts.
- `third_party/vulsim/vullib/`: bundled VUL headers used as the semantic
  reference for `Int<N>`/`UInt<N>`.

Generated directories such as `build/`, `build-linux/`, `dist/`, and `out/` are
not part of the source deliverable.

## Linux Dependencies

Install a C++17 compiler, CMake, LLVM/libclang, and Python 3.

Ubuntu/Debian example:

```bash
sudo apt-get update
sudo apt-get install -y build-essential cmake ninja-build llvm-dev libclang-dev clang python3
```

If LLVM is installed in a non-standard location, pass `--llvm-dir` or set
`LLVM_DIR`.

## Build On Linux

```bash
bash scripts/build_linux.sh
```

The default build directory is `build-linux`. The resulting executable is:

```bash
build-linux/predicate-expand
```

Explicit LLVM path example:

```bash
bash scripts/build_linux.sh --llvm-dir /usr/lib/llvm-18/lib/cmake/llvm
```

## Run From A Script

Use `scripts/run_case.sh` for repeatable command-line runs. It automatically
adds `-std=c++20` and the bundled VUL include directory.

```bash
bash scripts/run_case.sh tests/fixtures/int_basic.logic.cpp \
  --top hls_main \
  --format json \
  -o out/int_basic.json
```

Direct CLI equivalent:

```bash
build-linux/predicate-expand tests/fixtures/int_basic.logic.cpp \
  --top hls_main \
  --format json \
  --clang-arg -std=c++20 \
  --clang-arg -Ithird_party/vulsim/vullib \
  -o out/int_basic.json
```

Supported formats:

- `text`
- `json`
- `stable_json`
- `smt`

## Test On Linux

```bash
bash scripts/test_linux.sh
```

Strict Linux CI entry point:

```bash
bash scripts/ci_strict.sh
```

`test_linux.sh` builds the CLI, runs the unsafe-lowering guard, runs CTest, and
generates smoke outputs for `text`, `json`, `stable_json`, and `smt`.

## Test The vulrtltest Corpus

Use the corpus runner to process all ten known vulrtltest entry points:

```bash
bash scripts/test_vulrtltest_linux.sh /path/to/vulrtltest \
  --build-dir build-linux \
  --format stable_json
```

The repository also includes a GitHub Actions workflow that builds and tests the
CLI on Ubuntu 24.04 for every push and pull request.
