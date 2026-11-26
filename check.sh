#!/bin/bash
#==========================================================================
#  Linux 서버 취약점 점검 스크립트 (01 ~ 19)
#--------------------------------------------------------------------------
#  대상 OS : CentOS / RHEL 계열 Linux
#  실행    : curl -fsSL -o 학번-이름.sh <raw URL> && bash 학번-이름.sh   (root 권한 권장)
#  결과    : 스크립트와 같은 이름의 .txt 파일이 같은 폴더에 생성됨
#--------------------------------------------------------------------------
#  01. Default 계정 삭제              11. /etc/xinetd.conf 파일 권한 설정
#  02. 일반 계정 root 권한 관리        12. 사용자 history 파일 권한 설정
#  03. /etc/passwd 파일 권한 설정      13. /etc/profile 파일 권한 설정
#  04. /etc/group 파일 권한 설정       14. /etc/hosts 파일 권한 설정
#  05. 패스워드 사용 규칙 적용         15. /etc/issue 파일 권한 설정
#  06. 로그인 불필요 계정 Shell 제한   16. 홈 디렉터리 권한 설정
#  07. su 명령 사용 제한               17. 홈 디렉터리 환경파일 권한 설정
#  08. /etc/shadow 파일 권한 설정      18. PATH 환경변수 설정
#  09. UMASK 설정 관리                 19. Session Timeout 설정
#  10. SetUID, SetGID 설정 파일 점검
#==========================================================================

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
SCRIPT_NAME=$(basename "$0")
RESULT_FILE="$SCRIPT_DIR/${SCRIPT_NAME%.*}.txt"

: > "$RESULT_FILE"

RESULT_NO=()
RESULT_TITLE=()
RESULT_STAT=()

p()         { echo "$*" >> "$RESULT_FILE"; }
line_eq()   { p "=========================================================================="; }
line_dash() { p "--------------------------------------------------------------------------"; }
is_num()    { [[ "$1" =~ ^[0-9]+$ ]]; }
perm_ok()   { [ $(( 8#$1 & ~8#$2 & 07777 )) -eq 0 ]; }

item_start() {
    CUR_NO="$1"; CUR_TITLE="$2"
    p ""
    line_eq
    p " [$1] $2"
    line_eq
    p " ■ 점검 내용 : $3"
    p " ■ 판단 기준 : (양호) $4"
    p "               (취약) $5"
    p ""
    p " ■ 점검 현황"
}

item_end() {
    local stat="$1"; shift
    p ""
    p " ■ 점검 결과 : [ $stat ]"
    if [ "$stat" = "취약" ] && [ $# -gt 0 ]; then
        p ""
        p " ■ 조치 방법"
        for l in "$@"; do p "   $l"; done
    fi
    RESULT_NO+=("$CUR_NO")
    RESULT_TITLE+=("$CUR_TITLE")
    RESULT_STAT+=("$stat")
}

check_file_perm() {
    local f="$1" max="$2" label="${3:-$2 이하}" perm owner
    if [ ! -f "$f" ]; then
        p "   - $f 파일이 존재하지 않음"
        FP_STAT="N/A"
        return
    fi
    perm=$(stat -L -c %a "$f")
    owner=$(stat -L -c %U "$f")
    p "   - $(ls -alL "$f")"
    p "   - 소유자 : $owner  /  권한 : $perm   (기준 : root / $label)"
    if [ "$owner" = "root" ] && perm_ok "$perm" "$max"; then
        FP_STAT="양호"
    else
        FP_STAT="취약"
    fi
}

if [ -f /etc/redhat-release ]; then
    OS_INFO=$(cat /etc/redhat-release)
elif [ -f /etc/os-release ]; then
    OS_INFO=$(. /etc/os-release; echo "$PRETTY_NAME")
else
    OS_INFO=$(uname -s)
fi

line_eq
p "            Linux 서버 취약점 점검 결과 보고 (01 ~ 19)"
line_eq
p "  점검 일시   : $(date '+%Y-%m-%d %H:%M:%S')"
p "  호스트명    : $(hostname)"
p "  운영체제    : $OS_INFO"
p "  커널 버전   : $(uname -r)"
p "  점검 계정   : $(whoami) (UID=$EUID)"
p "  점검 스크립트 : $SCRIPT_NAME"
line_eq

if [ "$EUID" -ne 0 ]; then
    p "  ※ root 권한이 아닌 상태로 실행됨 - 일부 결과가 정확하지 않을 수 있음"
fi

item_start "01" "Default 계정 삭제" \
    "OS 설치 시 기본 생성되는 불필요한 계정(lp, uucp, nuucp) 존재 여부" \
    "lp, uucp, nuucp 계정이 존재하지 않음" \
    "lp, uucp, nuucp 계정 중 하나 이상 존재함"

if [ -f /etc/passwd ]; then
    FOUND=""
    for id in lp uucp nuucp; do
        ENTRY=$(grep "^${id}:" /etc/passwd)
        if [ -n "$ENTRY" ]; then
            FOUND="$FOUND $id"
            p "   - 발견 : $ENTRY"
        fi
    done
    if [ -z "$FOUND" ]; then
        p "   - 불필요한 기본 계정(lp, uucp, nuucp) 없음"
        item_end "양호"
    else
        item_end "취약" \
            "불필요한 계정 삭제 :${FOUND}" \
            "# userdel <계정명>     (예: userdel lp)"
    fi
else
    p "   - /etc/passwd 파일이 존재하지 않음"
    item_end "N/A"
fi

item_start "02" "일반 계정 root 권한 관리" \
    "root 이외에 UID가 0인 계정 존재 여부" \
    "UID 0 계정이 root 하나뿐임" \
    "root 이외에 UID 0 계정이 존재함"

if [ -f /etc/passwd ]; then
    UID0=$(awk -F: '$3==0 {print $1}' /etc/passwd)
    OTHERS=$(echo "$UID0" | grep -v '^root$')
    for u in $UID0; do
        p "   - UID 0 계정 : $(grep "^${u}:" /etc/passwd)"
    done
    if [ -z "$OTHERS" ]; then
        item_end "양호"
    else
        item_end "취약" \
            "root 이외 UID 0 계정 : $(echo $OTHERS)" \
            "# usermod -u <사용하지 않는 UID> <계정명>   (예: usermod -u 2001 test)"
    fi
else
    p "   - /etc/passwd 파일이 존재하지 않음"
    item_end "N/A"
fi

item_start "03" "/etc/passwd 파일 권한 설정" \
    "/etc/passwd 파일의 소유자 및 권한" \
    "소유자 root, 권한 644(-rw-r--r--) 이하" \
    "소유자가 root가 아니거나 권한이 644 초과"
check_file_perm /etc/passwd 644
item_end "$FP_STAT" "# chown root /etc/passwd" "# chmod 644 /etc/passwd"

item_start "04" "/etc/group 파일 권한 설정" \
    "/etc/group 파일의 소유자 및 권한" \
    "소유자 root, 권한 644(-rw-r--r--) 이하" \
    "소유자가 root가 아니거나 권한이 644 초과"
check_file_perm /etc/group 644
item_end "$FP_STAT" "# chown root /etc/group" "# chmod 644 /etc/group"

item_start "05" "패스워드 사용 규칙 적용" \
    "/etc/login.defs 의 패스워드 최소 길이, 최대/최소 사용 기간 설정" \
    "최소 길이 8자 이상, 최대 사용기간 70일 이하, 최소 사용기간 1일 이상" \
    "위 기준 중 하나라도 만족하지 않거나 미설정"

LOGIN_DEFS=/etc/login.defs
if [ -f "$LOGIN_DEFS" ]; then
    get_def() { awk -v k="$1" '$1==k {v=$2} END {print v}' "$LOGIN_DEFS"; }
    PW_LEN=$(get_def PASS_MIN_LEN)
    PW_MAX=$(get_def PASS_MAX_DAYS)
    PW_MIN=$(get_def PASS_MIN_DAYS)
    LEN_SRC="login.defs"
    if ! is_num "$PW_LEN" && [ -f /etc/security/pwquality.conf ]; then
        Q=$(awk -F= '/^[[:space:]]*minlen[[:space:]]*=/ {gsub(/[[:space:]]/,"",$2); v=$2} END {print v}' /etc/security/pwquality.conf)
        if is_num "$Q"; then
            PW_LEN="$Q"
            LEN_SRC="pwquality.conf minlen"
        fi
    fi
    PW_BAD=0
    sub_check() {
        if ! is_num "$2"; then
            p "   - $(printf '%-14s' "$1") : 미설정            (기준 : $5)  -> 취약"
            PW_BAD=1
        elif [ "$2" "$3" "$4" ]; then
            p "   - $(printf '%-14s' "$1") : $(printf '%-17s' "$2") (기준 : $5)  -> 양호"
        else
            p "   - $(printf '%-14s' "$1") : $(printf '%-17s' "$2") (기준 : $5)  -> 취약"
            PW_BAD=1
        fi
    }
    sub_check "PASS_MIN_LEN"  "$PW_LEN" -ge 8  "8자 이상"
    [ "$LEN_SRC" != "login.defs" ] && p "       (login.defs 미설정으로 $LEN_SRC 값 적용)"
    sub_check "PASS_MAX_DAYS" "$PW_MAX" -le 70 "70일 이하"
    sub_check "PASS_MIN_DAYS" "$PW_MIN" -ge 1  "1일 이상"
    if [ "$PW_BAD" -eq 0 ]; then
        item_end "양호"
    else
        item_end "취약" \
            "# vi /etc/login.defs 에서 아래와 같이 수정" \
            "  PASS_MAX_DAYS   70" \
            "  PASS_MIN_DAYS   1" \
            "  PASS_MIN_LEN    8" \
            "(CentOS 7 이상은 /etc/security/pwquality.conf 의 'minlen = 8' 도 함께 설정)"
    fi
else
    p "   - $LOGIN_DEFS 파일이 존재하지 않음"
    item_end "N/A"
fi

item_start "06" "로그인 불필요 계정 Shell 제한" \
    "로그인이 필요 없는 시스템 계정에 로그인 가능한 Shell 부여 여부" \
    "시스템 계정의 Shell이 /sbin/nologin 또는 /bin/false" \
    "시스템 계정에 로그인 가능한 Shell(/bin/bash 등)이 부여됨"

if [ -f /etc/passwd ]; then
    SHELL_BAD=""
    CHECKED=0
    for a in daemon bin sys adm listen nobody nobody4 noaccess diag operator games gopher; do
        grep -q "^${a}:" /etc/passwd || continue
        CHECKED=$((CHECKED + 1))
        SH=$(awk -F: -v u="$a" '$1==u {print $7}' /etc/passwd)
        case "$SH" in
            /sbin/nologin|/usr/sbin/nologin|/bin/false|/usr/bin/false) ST="양호" ;;
            *) ST="취약"; SHELL_BAD="$SHELL_BAD $a" ;;
        esac
        p "   - $(printf '%-10s : %-20s' "$a" "${SH:-(미지정)}") -> $ST"
    done
    if [ "$CHECKED" -eq 0 ]; then
        p "   - 점검 대상 시스템 계정 없음"
        item_end "양호"
    elif [ -z "$SHELL_BAD" ]; then
        item_end "양호"
    else
        item_end "취약" \
            "로그인 가능 Shell 부여 계정 :${SHELL_BAD}" \
            "# usermod -s /sbin/nologin <계정명>"
    fi
else
    p "   - /etc/passwd 파일이 존재하지 않음"
    item_end "N/A"
fi

item_start "07" "su 명령 사용 제한" \
    "su 명령을 wheel 그룹 사용자만 사용할 수 있도록 제한했는지 여부" \
    "/etc/pam.d/su 에 pam_wheel.so 설정 활성화 또는 su 파일이 wheel 그룹/4750 권한" \
    "su 명령을 모든 사용자가 사용할 수 있음"

PAM_OK=0
BIN_OK=0
PAM_SU=/etc/pam.d/su
if [ -f "$PAM_SU" ]; then
    PAM_LINE=$(grep -E '^[[:space:]]*auth[[:space:]]+required[[:space:]]+pam_wheel\.so' "$PAM_SU")
    if [ -n "$PAM_LINE" ]; then
        PAM_OK=1
        p "   - $PAM_SU : 설정 활성화"
        p "       $PAM_LINE"
    else
        p "   - $PAM_SU : pam_wheel.so 제한 설정 없음 (또는 주석 처리)"
        grep -E 'pam_wheel\.so' "$PAM_SU" | while IFS= read -r l; do p "       $l"; done
    fi
else
    p "   - $PAM_SU 파일이 존재하지 않음"
fi

SU_BIN=/bin/su
[ -e "$SU_BIN" ] || SU_BIN=/usr/bin/su
if [ -e "$SU_BIN" ]; then
    SU_PERM=$(stat -L -c %a "$SU_BIN")
    SU_GRP=$(stat -L -c %G "$SU_BIN")
    p "   - $(ls -alL "$SU_BIN")"
    if [ "$SU_GRP" = "wheel" ] && [ "${SU_PERM: -1}" = "0" ]; then
        BIN_OK=1
    fi
fi

WHEEL=$(grep '^wheel:' /etc/group 2>/dev/null)
if [ -n "$WHEEL" ]; then
    MEMBERS=$(echo "$WHEEL" | cut -d: -f4)
    p "   - wheel 그룹 구성원 : ${MEMBERS:-(없음)}"
else
    p "   - wheel 그룹이 존재하지 않음"
fi

if [ "$PAM_OK" -eq 1 ] || [ "$BIN_OK" -eq 1 ]; then
    item_end "양호"
else
    item_end "취약" \
        "# vi /etc/pam.d/su 에서 아래 줄의 주석(#) 제거" \
        "  auth    required    pam_wheel.so use_uid" \
        "# usermod -aG wheel <su 사용 허용 계정>"
fi

item_start "08" "/etc/shadow 파일 권한 설정" \
    "/etc/shadow 파일의 소유자 및 권한" \
    "소유자 root, 권한 400(-r--------) 이하" \
    "소유자가 root가 아니거나 권한이 400 초과"
check_file_perm /etc/shadow 400
item_end "$FP_STAT" "# chown root /etc/shadow" "# chmod 400 /etc/shadow"

item_start "09" "UMASK 설정 관리" \
    "/etc/profile 의 UMASK 설정 값" \
    "UMASK 값이 022 이상으로 설정됨 (그룹·기타 사용자 쓰기 권한 제거)" \
    "UMASK 미설정 또는 022 미만"

if [ -f /etc/profile ]; then
    UM_OK=0
    UM_LINES=$(grep -v '^[[:space:]]*#' /etc/profile | grep -iE '^[[:space:]]*umask[[:space:]]+[0-7]+')
    if [ -z "$UM_LINES" ]; then
        p "   - /etc/profile 에 UMASK 설정 없음"
    else
        while IFS= read -r l; do
            v=$(echo "$l" | awk '{print $2}')
            if [ $(( 8#$v & 022 )) -eq 18 ]; then
                UM_OK=1; ST="양호"
            else
                ST="취약"
            fi
            p "   - $(printf '%-20s' "$(echo $l)") -> $ST"
        done <<< "$UM_LINES"
    fi
    p "   - 현재 적용된 UMASK : $(umask)"
    if [ "$UM_OK" -eq 1 ]; then
        item_end "양호"
    else
        item_end "취약" \
            "# vi /etc/profile 맨 아래에 추가" \
            "  umask 022"
    fi
else
    p "   - /etc/profile 파일이 존재하지 않음"
    item_end "N/A"
fi

item_start "10" "SetUID, SetGID 설정 파일 점검" \
    "주요 실행 파일에 SetUID/SetGID 권한이 설정되어 있는지 여부" \
    "점검 대상 파일에 SetUID/SetGID 권한 없음" \
    "점검 대상 파일 중 SetUID/SetGID 권한이 설정된 파일 존재"

SUID_FILES="/sbin/dump /usr/bin/lpq-lpd /usr/bin/newgrp /sbin/restore /usr/bin/lpr /usr/sbin/lpc /sbin/unix_chkpwd /usr/sbin/lpc-lpd /usr/bin/at /usr/bin/lprm /usr/sbin/traceroute /usr/bin/lpq /usr/bin/lprm-lpd"
SUID_BAD=""
SUID_CNT=0
for f in $SUID_FILES; do
    [ -f "$f" ] || continue
    SUID_CNT=$((SUID_CNT + 1))
    m=$(stat -L -c %a "$f")
    if [ $(( 8#$m & 06000 )) -ne 0 ]; then
        ST="취약"; SUID_BAD="$SUID_BAD $f"
    else
        ST="양호"
    fi
    p "   - $(ls -alL "$f")  -> $ST"
done
if [ "$SUID_CNT" -eq 0 ]; then
    p "   - 점검 대상 파일 없음"
    item_end "양호"
elif [ -z "$SUID_BAD" ]; then
    item_end "양호"
else
    item_end "취약" \
        "SetUID/SetGID 설정 파일 :${SUID_BAD}" \
        "# chmod -s <파일명>     (불필요한 경우 권한 제거)"
fi

item_start "11" "/etc/xinetd.conf 파일 권한 설정" \
    "/etc/xinetd.conf 파일의 소유자 및 권한" \
    "소유자 root, 기타 사용자 쓰기 권한 없음" \
    "소유자가 root가 아니거나 기타 사용자 쓰기 권한 있음"
check_file_perm /etc/xinetd.conf 775 "기타 사용자 쓰기 권한 없음"
[ "$FP_STAT" = "N/A" ] && p "       (xinetd 미설치 시 점검 대상 아님)"
item_end "$FP_STAT" "# chown root /etc/xinetd.conf" "# chmod 600 /etc/xinetd.conf"

item_start "12" "사용자 history 파일 권한 설정" \
    "홈 디렉터리의 .sh_history, .bash_history, .history 파일 권한" \
    "history 파일에 그룹·기타 사용자 권한 없음 (600 이하)" \
    "history 파일에 그룹 또는 기타 사용자 권한이 있음"

HOMEDIRS=$(awk -F: 'length($6) > 0 {print $6}' /etc/passwd | sort -u | grep -v '^/$')
H_BAD=""
H_CNT=0
for dir in $HOMEDIRS; do
    for f in .sh_history .bash_history .history; do
        [ -f "$dir/$f" ] || continue
        H_CNT=$((H_CNT + 1))
        m=$(stat -L -c %a "$dir/$f")
        if [ $(( 8#$m & 077 )) -eq 0 ]; then
            ST="양호"
        else
            ST="취약"; H_BAD="$H_BAD $dir/$f"
        fi
        p "   - $(ls -alL "$dir/$f")  -> $ST"
    done
done
if [ "$H_CNT" -eq 0 ]; then
    p "   - history 파일 없음"
    item_end "양호"
elif [ -z "$H_BAD" ]; then
    item_end "양호"
else
    item_end "취약" \
        "권한 초과 파일 :${H_BAD}" \
        "# chmod 600 <파일명>" \
        "# chown <해당 계정> <파일명>"
fi

item_start "13" "/etc/profile 파일 권한 설정" \
    "/etc/profile 파일의 소유자 및 권한" \
    "소유자 root, 권한 644(-rw-r--r--) 이하" \
    "소유자가 root가 아니거나 권한이 644 초과"
check_file_perm /etc/profile 644
item_end "$FP_STAT" "# chown root /etc/profile" "# chmod 644 /etc/profile"

item_start "14" "/etc/hosts 파일 권한 설정" \
    "/etc/hosts 파일의 소유자 및 권한" \
    "소유자 root, 권한 644(-rw-r--r--) 이하" \
    "소유자가 root가 아니거나 권한이 644 초과"
check_file_perm /etc/hosts 644
item_end "$FP_STAT" "# chown root /etc/hosts" "# chmod 644 /etc/hosts"

item_start "15" "/etc/issue 파일 권한 설정" \
    "/etc/issue 파일의 소유자 및 권한" \
    "소유자 root, 그룹·기타 사용자 쓰기·실행 권한 없음" \
    "소유자가 root가 아니거나 그룹·기타 사용자 쓰기·실행 권한 있음"
check_file_perm /etc/issue 744 "그룹·기타 쓰기·실행 권한 없음"
item_end "$FP_STAT" "# chown root /etc/issue" "# chmod 644 /etc/issue"

item_start "16" "홈 디렉터리 권한 설정" \
    "/etc/passwd 에 등록된 홈 디렉터리의 권한" \
    "홈 디렉터리에 그룹 쓰기, 기타 사용자 읽기·쓰기 권한 없음" \
    "그룹 쓰기 또는 기타 사용자 읽기·쓰기 권한이 있는 홈 디렉터리 존재"

HOMEDIRS=$(awk -F: 'length($6) > 0 {print $6}' /etc/passwd | sort -u | grep -v '/tmp' | grep -v 'uucppublic')
HD_BAD=""
for dir in $HOMEDIRS; do
    if [ -d "$dir" ]; then
        m=$(stat -L -c %a "$dir")
        if [ $(( 8#$m & 026 )) -eq 0 ]; then
            ST="양호"
        else
            ST="취약"; HD_BAD="$HD_BAD $dir"
        fi
        p "   - $(printf '%-24s : %-5s' "$dir" "$m") -> $ST"
    else
        p "   - $(printf '%-24s : %-5s' "$dir" "없음") -> 점검 제외"
    fi
done
if [ -z "$HD_BAD" ]; then
    item_end "양호"
else
    item_end "취약" \
        "권한 초과 디렉터리 :${HD_BAD}" \
        "# chmod g-w,o-rw <디렉터리>"
fi

item_start "17" "홈 디렉터리 환경파일 권한 설정" \
    "홈 디렉터리의 환경파일(.profile, .bashrc 등) 권한" \
    "환경파일에 그룹·기타 사용자 쓰기·실행 권한 없음" \
    "그룹 또는 기타 사용자 쓰기·실행 권한이 있는 환경파일 존재"

HOMEDIRS=$(awk -F: 'length($6) > 0 {print $6}' /etc/passwd | sort -u)
ENV_FILES=".profile .cshrc .kshrc .login .bash_profile .bashrc .bash_login .exrc .netrc .history .sh_history .bash_history .dtprofile"
EF_BAD=""
EF_CNT=0
for dir in $HOMEDIRS; do
    for f in $ENV_FILES; do
        [ -f "$dir/$f" ] || continue
        EF_CNT=$((EF_CNT + 1))
        m=$(stat -L -c %a "$dir/$f")
        if [ $(( 8#$m & 033 )) -eq 0 ]; then
            ST="양호"
        else
            ST="취약"; EF_BAD="$EF_BAD $dir/$f"
        fi
        p "   - $(printf '%-36s : %-5s' "$dir/$f" "$m") -> $ST"
    done
done
if [ "$EF_CNT" -eq 0 ]; then
    p "   - 환경파일 없음"
    item_end "양호"
elif [ -z "$EF_BAD" ]; then
    item_end "양호"
else
    item_end "취약" \
        "권한 초과 파일 :${EF_BAD}" \
        "# chmod go-wx <파일명>"
fi

item_start "18" "PATH 환경변수 설정" \
    "PATH 환경변수에 현재 디렉터리(.)가 포함되어 있는지 여부" \
    "PATH에 '.' 또는 빈 항목(::)이 없음" \
    "PATH에 '.' 또는 빈 항목(::)이 포함됨"

p "   - PATH : $PATH"
PATH_BAD=0
case ":$PATH:" in
    *:.:*|*::*) PATH_BAD=1 ;;
esac
if [ "$PATH_BAD" -eq 0 ]; then
    item_end "양호"
else
    item_end "취약" \
        "# vi /etc/profile 또는 ~/.bash_profile 에서 PATH의 '.' 및 '::' 제거"
fi

item_start "19" "Session Timeout 설정" \
    "/etc/profile 의 TMOUT 설정 값" \
    "TMOUT 값이 1 ~ 300초로 설정됨" \
    "TMOUT 미설정 또는 300초 초과"

if [ -f /etc/profile ]; then
    TMOUT_VALUE=$(grep -v '^[[:space:]]*#' /etc/profile | grep -oE 'TMOUT=[0-9]+' | tail -1 | cut -d= -f2)
    if [ -z "$TMOUT_VALUE" ]; then
        p "   - TMOUT 미설정            (기준 : 1 ~ 300초)  -> 취약"
        TM_STAT="취약"
    elif [ "$TMOUT_VALUE" -gt 0 ] && [ "$TMOUT_VALUE" -le 300 ]; then
        p "   - TMOUT = $(printf '%-15s' "$TMOUT_VALUE") (기준 : 1 ~ 300초)  -> 양호"
        TM_STAT="양호"
    else
        p "   - TMOUT = $(printf '%-15s' "$TMOUT_VALUE") (기준 : 1 ~ 300초)  -> 취약"
        TM_STAT="취약"
    fi
    item_end "$TM_STAT" \
        "# vi /etc/profile 맨 아래에 추가" \
        "  TMOUT=300" \
        "  export TMOUT"
else
    p "   - /etc/profile 파일이 존재하지 않음"
    item_end "N/A"
fi

GOOD=0; BAD=0; NA=0
p ""
line_eq
p " [ 점검 결과 요약 ]"
line_eq
for i in "${!RESULT_NO[@]}"; do
    case "${RESULT_STAT[$i]}" in
        양호) GOOD=$((GOOD + 1)) ;;
        취약) BAD=$((BAD + 1)) ;;
        *)    NA=$((NA + 1)) ;;
    esac
    S="${RESULT_STAT[$i]}"
    [ "$S" = "N/A" ] && S="N/A "
    p "   [ $S ]  ${RESULT_NO[$i]}. ${RESULT_TITLE[$i]}"
done
line_dash
TOTAL=$((GOOD + BAD))
if [ "$TOTAL" -gt 0 ]; then
    SCORE=$((GOOD * 100 / TOTAL))
else
    SCORE=0
fi
p "   양호 : $GOOD   취약 : $BAD   N/A : $NA   ->   보안 준수율 : ${SCORE}%"
line_eq
p "   결과 파일 : $RESULT_FILE"
line_eq

if [ -t 1 ]; then
    G=$'\e[1;32m'; R=$'\e[1;31m'; Y=$'\e[1;33m'; N=$'\e[0m'
    sed -e "s/\[ 양호 \]/${G}[ 양호 ]${N}/g" \
        -e "s/\[ 취약 \]/${R}[ 취약 ]${N}/g" \
        -e "s/\[ N\/A \{1,2\}\]/${Y}&${N}/g" \
        -e "s/-> 양호/-> ${G}양호${N}/g" \
        -e "s/-> 취약/-> ${R}취약${N}/g" "$RESULT_FILE"
else
    cat "$RESULT_FILE"
fi
