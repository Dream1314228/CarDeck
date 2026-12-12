#!/bin/sh
# 编译单个 .m
# $1 src  $2 obj目录  $3 target  $4 pch  $5 源码目录  $6 优化级别
# $7 PCH 哈希  $8 对象缓存目录  $9 依赖缓存目录  ${10} 编译器标识
src="$1"
obj="$2/$(basename "$src" .m).o"
pch="$4"
cache_obj="$8"
deps_dir="$9"
base="$(basename "$src" .m)"
deps="$deps_dir/$base.d"
latest="$deps_dir/$base.key"
lst="$deps_dir/$base.lst"
helper="$(cd "$(dirname "$0")" && pwd)/depkey.py"

# 1) build/obj 里的 .o 已经比源文件、PCH、所有头新
if [ -f "$obj" ] && [ "$obj" -nt "$src" ] && [ "$obj" -nt "$pch" ] \
   && [ -z "$(find "$5" -maxdepth 1 -name "*.h" -newer "$obj" -print -quit)" ]; then
  exit 0
fi

# 2) 上次缓存的对象还在，且没有依赖比它新（不启 Python）
cached=""
[ -f "$latest" ] && cached="$cache_obj/$(cat "$latest").o"
if [ -f "$lst" ] && [ -f "$cached" ] && [ "$cached" -nt "$src" ] && [ "$cached" -nt "$pch" ]; then
  stale=""
  if [ -f "$lst" ]; then
    while IFS= read -r p; do
      [ -n "$p" ] && [ "$p" -nt "$cached" ] && { stale=1; break; }
    done < "$lst"
  fi
  if [ -z "$stale" ]; then
    ln -f "$cached" "$obj"
    echo "  缓存 $base.m"
    exit 0
  fi
fi

# 3) 内容哈希命中（源文件/头文件被 touch 或回退时）
key=$(python3 "$helper" check "$src" "$deps" "$7" "$6" "$3" "${10}" "$cache_obj" "$lst") || key=""
if [ -n "$key" ] && [ -f "$cache_obj/$key.o" ]; then
  printf '%s' "$key" > "$latest"
  ln -f "$cache_obj/$key.o" "$obj"
  echo "  缓存 $base.m"
  exit 0
fi

# 4) 真编译
rm -f "$obj" "$obj.d"
clang $3 -fobjc-arc "$6" -w -include-pch "$pch" -MMD -MF "$obj.d" -c "$src" -o "$obj" || exit 1
key=$(python3 "$helper" save "$src" "$obj.d" "$deps" "$7" "$6" "$3" "${10}" "$cache_obj") || exit 1
printf '%s' "$key" > "$latest"
ln -f "$obj" "$cache_obj/$key.o" 2>/dev/null || cp "$obj" "$cache_obj/$key.o"
echo "  重编 $base.m"
