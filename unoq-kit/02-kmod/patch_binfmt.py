#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
# Linux 커널 fs/binfmt_misc.c 를 고치는 패치. 커널과 같은 라이선스.
"""binfmt_misc.c (Linux 6.16.7) 를 CONFIG_BINFMT_MISC 없이 빌드된 커널용 외부 모듈로 고친다.

- 실행 중인 커널에는 struct user_namespace::binfmt_misc 필드,
  init_binfmt_misc, /proc/sys/fs/binfmt_misc 마운트 지점이 없다.
- 모듈 안에 전역 인스턴스 하나(bm_global)를 두고 (6.7 이전 동작),
  최상위 user namespace 에서만 마운트를 허용한다 (FS_USERNS_MOUNT 제거).
- 각 치환은 정확히 한 번 일치해야 하며, 아니면 중단한다.
"""
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
text = open(src, encoding="utf-8").read()


def sub_once(pattern, replacement, s, regex=True):
    if regex:
        new, n = re.subn(pattern, lambda m: replacement, s, flags=re.S)
    else:
        n = s.count(pattern)
        new = s.replace(pattern, replacement)
    if n != 1:
        raise SystemExit(f"[patch] 일치 횟수 {n} (1이어야 함): {pattern[:70]!r}")
    return new


HEADER = r'''#include "internal.h"
#include <linux/sysctl.h>

/*
 * UNO Q out-of-tree build for 6.16.7-g0dd6551ae96b (built with
 * CONFIG_BINFMT_MISC unset): the running kernel has no
 * struct user_namespace::binfmt_misc member, no init_binfmt_misc and no
 * /proc/sys/fs/binfmt_misc mount point.  Keep one global instance
 * (pre-6.7 behaviour) and only allow mounts from the initial user namespace.
 */
struct binfmt_misc {
	struct list_head entries;
	rwlock_t entries_lock;
	bool enabled;
};

static struct binfmt_misc bm_global = {
	.entries = LIST_HEAD_INIT(bm_global.entries),
	.entries_lock = __RW_LOCK_UNLOCKED(bm_global.entries_lock),
	.enabled = true,
};

static struct ctl_table_header *bm_sysctl_hdr;
'''
text = sub_once('#include "internal.h"\n', HEADER, text, regex=False)

# 1) 호출자 네임스페이스 대신 전역 인스턴스
text = sub_once(
    r"static struct binfmt_misc \*load_binfmt_misc\(void\)\n\{.*?\n\}\n",
    "static struct binfmt_misc *load_binfmt_misc(void)\n{\n\treturn &bm_global;\n}\n",
    text,
)

# 2) inode -> 전역 인스턴스
text = sub_once(
    "\treturn inode->i_sb->s_user_ns->binfmt_misc;\n",
    "\treturn &bm_global;\n",
    text,
    regex=False,
)

# 3) bm_fill_super: user_ns 필드 할당/기록 제거, 최상위 네임스페이스만 허용
text = sub_once(
    r"\tmisc = user_ns->binfmt_misc;\n\tif \(!misc\) \{.*?smp_store_release\(&user_ns->binfmt_misc, misc\);\n\t\}\n",
    "\t/* UNO Q: single global instance, initial user namespace only */\n"
    "\tif (user_ns != &init_user_ns)\n"
    "\t\treturn -EPERM;\n"
    "\tmisc = &bm_global;\n",
    text,
)

# 4) 비특권 user namespace 마운트 금지
text = sub_once(
    r"\t\.fs_flags\s*=\s*FS_USERNS_MOUNT,\n",
    "\t.fs_flags\t= 0, /* UNO Q: no unprivileged userns mounts */\n",
    text,
)

# 5) init/exit 에서 /proc/sys/fs/binfmt_misc 마운트 지점 등록/해제
text = sub_once(
    r"static int __init init_misc_binfmt\(void\)\n\{.*?\n\}\n",
    r'''static int __init init_misc_binfmt(void)
{
	int err;

	bm_sysctl_hdr = register_sysctl_mount_point("fs/binfmt_misc");
	if (!bm_sysctl_hdr)
		pr_warn("binfmt_misc: could not register /proc/sys/fs/binfmt_misc\n");
	err = register_filesystem(&bm_fs_type);
	if (err) {
		if (bm_sysctl_hdr)
			unregister_sysctl_table(bm_sysctl_hdr);
		return err;
	}
	insert_binfmt(&misc_format);
	return 0;
}
''',
    text,
)
text = sub_once(
    r"static void __exit exit_misc_binfmt\(void\)\n\{.*?\n\}\n",
    '''static void __exit exit_misc_binfmt(void)
{
	unregister_binfmt(&misc_format);
	unregister_filesystem(&bm_fs_type);
	if (bm_sysctl_hdr)
		unregister_sysctl_table(bm_sysctl_hdr);
}
''',
    text,
)

# 안전 확인: 실행 중인 커널에 없는 것을 참조하면 안 됨 (주석은 제외하고 코드만 검사)
code_only = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)
code_only = re.sub(r"//[^\n]*", "", code_only)
for bad in ("->binfmt_misc", "init_binfmt_misc", "FS_USERNS_MOUNT"):
    hits = [i + 1 for i, line in enumerate(code_only.splitlines()) if bad in line]
    if hits:
        raise SystemExit(f"[patch] 패치 후에도 코드에 남아 있음: {bad} (줄 {hits})")
for i, line in enumerate(text.splitlines()):
    if "->binfmt_misc" in line:
        print(f"[patch] 참고: 주석 안에만 남은 문자열 {i + 1}행: {line.strip()}")

open(dst, "w", encoding="utf-8").write(text)
print(f"[patch] OK -> {dst}")
