; The object the linker's tests read. Make it again with:
; llc -O2 -filetype=obj -relocation-model=pic -code-model=tiny tiny.ll -o tiny.o
target triple = "aarch64-unknown-linux-android28"
@text = internal constant [4 x i8] c"hey\00"
@table = internal constant [2 x ptr] [ptr @text, ptr @puts]
@count = internal global i32 7
@blank = internal global [100 x i32] zeroinitializer
@environ = external global ptr
@llvm.global_ctors = appending global [1 x { i32, ptr, ptr }] [{ i32, ptr, ptr } { i32 65535, ptr @begin, ptr null }]
declare i32 @puts(ptr)
define internal void @begin() {
  store volatile i32 1, ptr @blank
  ret void
}
define i32 @entry(i64 %i) {
  %p = getelementptr ptr, ptr @table, i64 %i
  %s = load volatile ptr, ptr %p
  %r = call i32 @puts(ptr %s)
  %n = load volatile i32, ptr @count
  %e = load volatile ptr, ptr @environ
  %z = add i32 %r, %n
  ret i32 %z
}
