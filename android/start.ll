; What the NDK's start file and compiler runtime gave the library. It is LLVM IR because Blood's own
; functions use thread-local storage on entry, and this is what provides it.
source_filename = "start.ll"
target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i8:8:32-i16:16:32-i64:64-i128:128-n32:64-S128-Fn32"
target triple = "aarch64-unknown-linux-android28"

; Identifies this library to the C library's exit and fork handlers.
@__dso_handle = hidden constant ptr @__dso_handle
@llvm.global_dtors = appending global [1 x { i32, ptr, ptr }] [{ i32, ptr, ptr } { i32 65535, ptr @unload, ptr null }]
; Calls to this appear only when machine code is made, after the optimizer has dropped what is unused.
@llvm.used = appending global [1 x ptr] [ptr @__emutls_get_address], section "llvm.metadata"

declare i32 @__cxa_atexit(ptr, ptr, ptr)
declare void @__cxa_finalize(ptr)
declare i32 @__register_atfork(ptr, ptr, ptr, ptr)
declare i32 @pthread_once(ptr, ptr)
declare i32 @pthread_key_create(ptr, ptr)
declare i32 @pthread_key_delete(i32)
declare ptr @pthread_getspecific(i32)
declare i32 @pthread_setspecific(i32, ptr)
declare ptr @calloc(i64, i64)
declare i32 @posix_memalign(ptr, i64, i64)
declare void @free(ptr)
declare void @abort() noreturn
declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64(ptr, i8, i64, i1)

; The C library passes a handler one argument, which a function without parameters ignores.
define hidden i32 @atexit(ptr %f) nounwind {
  %r = call i32 @__cxa_atexit(ptr %f, ptr null, ptr @__dso_handle)
  ret i32 %r
}

define hidden i32 @pthread_atfork(ptr %prepare, ptr %parent, ptr %child) nounwind {
  %r = call i32 @__register_atfork(ptr %prepare, ptr %parent, ptr %child, ptr @__dso_handle)
  ret i32 %r
}

; Android calls this when it unloads the library. The key must go, or a thread that ends later would
; call `drop_table` in memory that is no longer there.
define internal void @unload() nounwind {
  call void @__cxa_finalize(ptr @__dso_handle)
  %n = load atomic i64, ptr @variables acquire, align 8
  %used = icmp ne i64 %n, 0
  br i1 %used, label %delete, label %done
delete:
  %k = load i32, ptr @key, align 4
  %r = call i32 @pthread_key_delete(i32 %k)
  br label %done
done:
  ret void
}

; Emulated thread-local storage, as compilers use it below API 29. Each variable has a control block:
; its size, its alignment, its number (0 until first used) and its first value (null for zeros). Each
; thread has a table of 64 pointers, indexed by that number.
%control = type { i64, i64, i64, ptr }
@variables = internal global i64 0, align 8
@once = internal global i32 0, align 4
@key = internal global i32 0, align 4

define internal void @make_key() nounwind {
  %e = call i32 @pthread_key_create(ptr @key, ptr @drop_table)
  %bad = icmp ne i32 %e, 0
  br i1 %bad, label %fail, label %done
fail:
  call void @abort()
  unreachable
done:
  ret void
}

define internal void @drop_table(ptr %table) nounwind {
  br label %next
next:
  %i = phi i64 [ 0, %0 ], [ %j, %next ]
  %at = getelementptr ptr, ptr %table, i64 %i
  %p = load ptr, ptr %at, align 8
  call void @free(ptr %p)
  %j = add i64 %i, 1
  %end = icmp eq i64 %j, 64
  br i1 %end, label %done, label %next
done:
  call void @free(ptr %table)
  ret void
}

define hidden ptr @__emutls_get_address(ptr %c) nounwind {
  %numberp = getelementptr %control, ptr %c, i64 0, i32 2
  %known = load atomic i64, ptr %numberp acquire, align 8
  %new = icmp eq i64 %known, 0
  br i1 %new, label %claim, label %numbered

; Two threads may both take a number; the first one stays.
claim:
  %o = call i32 @pthread_once(ptr @once, ptr @make_key)
  %before = atomicrmw add ptr @variables, i64 1 acq_rel, align 8
  %mine = add i64 %before, 1
  %swap = cmpxchg ptr %numberp, i64 0, i64 %mine acq_rel acquire, align 8
  %seen = extractvalue { i64, i1 } %swap, 0
  %won = extractvalue { i64, i1 } %swap, 1
  %claimed = select i1 %won, i64 %mine, i64 %seen
  br label %numbered

numbered:
  %number = phi i64 [ %known, %0 ], [ %claimed, %claim ]
  %fits = icmp ult i64 %number, 64
  br i1 %fits, label %find, label %fail

find:
  %k = load i32, ptr @key, align 4
  %old = call ptr @pthread_getspecific(i32 %k)
  %none = icmp eq ptr %old, null
  br i1 %none, label %start, label %ready

start:
  %fresh = call ptr @calloc(i64 64, i64 8)
  %nomem = icmp eq ptr %fresh, null
  br i1 %nomem, label %fail, label %keep
keep:
  %s = call i32 @pthread_setspecific(i32 %k, ptr %fresh)
  %unset = icmp ne i32 %s, 0
  br i1 %unset, label %fail, label %ready

ready:
  %table = phi ptr [ %old, %find ], [ %fresh, %keep ]
  %slot = getelementptr ptr, ptr %table, i64 %number
  %have = load ptr, ptr %slot, align 8
  %missing = icmp eq ptr %have, null
  br i1 %missing, label %make, label %found
found:
  ret ptr %have

make:
  %size = load i64, ptr %c, align 8
  %alignp = getelementptr %control, ptr %c, i64 0, i32 1
  %want = load i64, ptr %alignp, align 8
  %small = icmp ult i64 %want, 16
  %align = select i1 %small, i64 16, i64 %want
  %e = call i32 @posix_memalign(ptr %slot, i64 %align, i64 %size)
  %bad = icmp ne i32 %e, 0
  br i1 %bad, label %fail, label %fill
fill:
  %memory = load ptr, ptr %slot, align 8
  %firstp = getelementptr %control, ptr %c, i64 0, i32 3
  %first = load ptr, ptr %firstp, align 8
  %zero = icmp eq ptr %first, null
  br i1 %zero, label %clear, label %copy
clear:
  call void @llvm.memset.p0.i64(ptr %memory, i8 0, i64 %size, i1 false)
  ret ptr %memory
copy:
  call void @llvm.memcpy.p0.p0.i64(ptr %memory, ptr %first, i64 %size, i1 false)
  ret ptr %memory

fail:
  call void @abort()
  unreachable
}
