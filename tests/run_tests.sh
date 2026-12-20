#!/usr/bin/env bash
# Автоматический прогон тестов для transpose_matrix.sh.
# Запуск: bash tests/run_tests.sh

set -u

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/transpose_matrix.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

readonly NOCOLOR=$'\033[0m'
readonly FG_RED=$'\033[1;91m'
readonly FG_GREEN=$'\033[1;32m'
readonly FG_CYAN=$'\033[0;36m'

declare -gi pass=0
declare -gi fail=0

report() {
    local name=$1 status=$2 detail=${3:-}
    if [[ "$status" == ok ]]; then
        printf '%sPASS%s  %s\n' "$FG_GREEN" "$NOCOLOR" "$name"
        ((pass++))
    else
        printf '%sFAIL%s  %s  (%s)\n' "$FG_RED" "$NOCOLOR" "$name" "$detail"
        ((fail++))
    fi
}

# Ожидаем: ненулевой код возврата, сообщение об ошибке и справка.
expect_error() {
    local name=$1; shift
    local out rc
    out=$("$SCRIPT" "$@" 2>&1); rc=$?
    if (( rc != 0 )) && [[ "$out" == *'Ошибка'* ]] && [[ "$out" == *'ИСПОЛЬЗОВАНИЕ'* ]]; then
        report "$name" ok
    else
        report "$name" fail "код=$rc, нет ошибки или справки"
    fi
}

# Ожидаем: успех, содержимое выходного файла совпадает с ожидаемыми строками.
# Аргументы: <имя> <содержимое_файла> <имя_файла> [ожидаемые_строки...]
matrix_case() {
    local name=$1 content=$2 filename=$3; shift 3
    local -a expected=("$@")
    local dir="$TMP/case_${pass}_${fail}"
    mkdir -p "$dir"
    printf '%b' "$content" > "$dir/$filename"

    local out rc outfile
    out=$("$SCRIPT" "$dir/$filename" 2>&1); rc=$?

    if [[ "$filename" == *.* && "${filename##*.}" != "$filename" ]]; then
        outfile="$dir/${filename%.*}.transposed.${filename##*.}"
    else
        outfile="$dir/$filename.transposed"
    fi

    if (( rc != 0 )); then
        report "$name" fail "скрипт завершился с кодом $rc: $out"
        return
    fi
    if [[ ! -f "$outfile" ]]; then
        report "$name" fail "не создан файл $outfile"
        return
    fi

    printf '%s\n' "${expected[@]}" > "$dir/expected"
    if diff -u "$dir/expected" "$outfile" > /dev/null 2>&1; then
        report "$name" ok
    else
        report "$name" fail "содержимое файла отличается от ожидаемого"
    fi
}

printf '%s%s%s\n' "$FG_CYAN" '=== Тесты варианта 15: транспонирование матрицы ===' "$NOCOLOR"
printf '\n'
printf '%s\n' '--- Ошибки и опции ---'

expect_error 'нет аргументов'
expect_error 'неизвестная опция' --bogus
expect_error 'два имени файлов' a.txt b.txt

out=$("$SCRIPT" -h 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *'ИСПОЛЬЗОВАНИЕ'* ]] && report '-h: справка' ok || report '-h: справка' fail

out=$("$SCRIPT" --help 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *'ФОРМАТ ФАЙЛА'* ]] && report '--help: справка' ok || report '--help: справка' fail

out=$("$SCRIPT" -a 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *'ВАРИАНТ 15'* && "$out" == *'Лицензия'* && "$out" == *MIT* ]] && \
    report '-a: вариант, задание, команда, лицензия' ok || \
    report '-a: вариант, задание, команда, лицензия' fail

out=$("$SCRIPT" --version 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *'1.0.0'* ]] && report '--version: версия' ok || report '--version: версия' fail

expect_error 'несуществующий файл' "$TMP/no_such_file.txt"

: > "$TMP/empty.txt"
expect_error 'пустой файл' "$TMP/empty.txt"

printf '1 2\n\n3 4\n' > "$TMP/blank.txt"
expect_error 'пустая строка внутри матрицы' "$TMP/blank.txt"

# Строка из пробелов: $line не пуст, но read -ra даёт пустой массив.
printf '   \n' > "$TMP/spaces.txt"
expect_error 'строка из одних пробелов' "$TMP/spaces.txt"

# Пробельная строка между двумя нормальными строками матрицы.
printf '1 2\n   \n3 4\n' > "$TMP/spaces_between.txt"
expect_error 'пробельная строка между строками матрицы' "$TMP/spaces_between.txt"

printf '1 x\n2 3\n' > "$TMP/notint.txt"
expect_error 'нечисловое значение' "$TMP/notint.txt"

printf '1 2 3\n4 5\n' > "$TMP/ragged.txt"
expect_error 'разная длина строк' "$TMP/ragged.txt"

printf '\n'
printf '%s\n' '--- Корректные матрицы ---'

matrix_case 'матрица 2x3' '1 2 3\n4 5 6' 'matrix.txt' '1 4' '2 5' '3 6'
matrix_case 'матрица 3x2 (отрицательные)' '-10 2\n0 -3\n7 100' 'm.txt' '-10 0 7' '2 -3 100'
matrix_case 'матрица 1x3' '1 2 3' 'row.txt' '1' '2' '3'
matrix_case 'матрица 3x1' '1\n2\n3' 'col.txt' '1 2 3'
matrix_case 'матрица 1x1' '42' 'one.txt' '42'
matrix_case 'файл без расширения' '1 2\n3 4' 'matrix' '1 3' '2 4'
matrix_case 'файл с CRLF' '1 2\r\n3 4\r\n' 'crlf.txt' '1 3' '2 4'

printf '\n'
printf '1 2\n3 4\n' > "$TMP/dashy.txt"
out=$(bash "$SCRIPT" -- "$TMP/dashy.txt" 2>&1); rc=$?
if (( rc == 0 )) && [[ -f "$TMP/dashy.transposed.txt" ]]; then
    report 'разделитель -- перед именем файла' ok
else
    report 'разделитель -- перед именем файла' fail "код=$rc: $out"
fi
printf '%s%s%s\n' "$FG_CYAN" '=== Итог ===' "$NOCOLOR"
printf 'Пройдено: %d, провалено: %d\n' "$pass" "$fail"

if (( fail > 0 )); then
    exit 1
fi
exit 0
