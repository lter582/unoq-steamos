#!/usr/bin/env python3
"""SteamOS rootfs 조립기.

casync 인덱스(.caibx)와 HTTP 청크 저장소(.castr)로 rootfs.img를 만든다.
- 청크마다 해시 검증 (casync 규칙: 기본 SHA-256, 플래그에 따라 SHA-512/256)
- 0으로만 된 청크는 쓰지 않음 (sparse 파일)
- 완료한 청크 id를 --done 파일에 기록해 이어받기 지원
- 끝나면 이미지 전체 SHA-256을 --sha256 값과 대조
"""
import argparse
import hashlib
import os
import struct
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

import requests
import zstandard

CA_FORMAT_INDEX = 0x96824D9C7B129FF9
CA_FORMAT_TABLE = 0xE75B9E112F17417D
CA_FORMAT_TABLE_TAIL_MARKER = 0x4B4F050E5549ECD1
CA_FORMAT_SHA512_256 = 0x2000000000000000


def parse_caibx(path):
    with open(path, "rb") as f:
        data = f.read()
    size, typ, flags, cmin, cavg, cmax = struct.unpack_from("<6Q", data, 0)
    if size != 48 or typ != CA_FORMAT_INDEX:
        raise SystemExit("caibx 헤더가 올바르지 않음")
    _tsize, ttype = struct.unpack_from("<2Q", data, 48)
    if ttype != CA_FORMAT_TABLE:
        raise SystemExit("caibx 테이블 헤더가 올바르지 않음")
    (marker,) = struct.unpack_from("<Q", data, len(data) - 8)
    if marker != CA_FORMAT_TABLE_TAIL_MARKER:
        raise SystemExit("caibx 꼬리 표식이 올바르지 않음")
    chunks = []
    pos, prev = 64, 0
    while pos + 40 <= len(data):
        (end,) = struct.unpack_from("<Q", data, pos)
        if end == 0:
            break
        if end <= prev:
            raise SystemExit(f"caibx 오프셋이 증가하지 않음 (pos={pos})")
        chunks.append((prev, end, data[pos + 8 : pos + 40].hex()))
        prev = end
        pos += 40
    return flags, (cmin, cavg, cmax), chunks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--caibx", required=True)
    ap.add_argument("--out")
    ap.add_argument("--store", action="append", default=[])
    ap.add_argument("--done")
    ap.add_argument("--sha256")
    ap.add_argument("--threads", type=int, default=8)
    ap.add_argument("--info", action="store_true", help="인덱스 정보만 출력")
    a = ap.parse_args()

    flags, csz, chunks = parse_caibx(a.caibx)
    total = chunks[-1][1]
    hname = "sha512_256" if flags & CA_FORMAT_SHA512_256 else "sha256"
    by_id = {}
    for s, e, c in chunks:
        by_id.setdefault(c, []).append((s, e))
    print(
        f"[index] chunks={len(chunks)} unique={len(by_id)} image_size={total} "
        f"({total / 2**30:.2f} GiB) chunk_min/avg/max={csz} hash={hname}",
        flush=True,
    )
    if a.info:
        return
    if not (a.out and a.store and a.done):
        raise SystemExit("--out, --store, --done 필요")

    done = set()
    if os.path.exists(a.done):
        with open(a.done) as f:
            done = {l.strip() for l in f if l.strip()}
    todo = [c for c in by_id if c not in done]
    print(f"[resume] done={len(done)} todo={len(todo)}", flush=True)

    if not os.path.exists(a.out):
        with open(a.out, "wb") as f:
            f.truncate(total)
    elif os.path.getsize(a.out) != total:
        raise SystemExit("기존 출력 파일 크기가 인덱스와 다름")
    fd = os.open(a.out, os.O_WRONLY)

    lock = threading.Lock()
    local = threading.local()
    donef = open(a.done, "a")
    st = {"n": 0, "dl": 0, "zero": 0, "t0": time.time()}

    def tools():
        if not hasattr(local, "s"):
            local.s = requests.Session()
            local.d = zstandard.ZstdDecompressor()
        return local.s, local.d

    def work(cid):
        sess, dec = tools()
        spans = by_id[cid]
        want = spans[0][1] - spans[0][0]
        err = None
        for attempt in range(8):
            for store in a.store:
                url = f"{store}/{cid[:4]}/{cid}.cacnk"
                try:
                    r = sess.get(url, timeout=90)
                except Exception as ex:  # 네트워크 오류는 재시도
                    err = f"{type(ex).__name__}: {ex}"
                    continue
                if r.status_code != 200:
                    err = f"HTTP {r.status_code} {url}"
                    continue
                comp = r.content
                raw = dec.decompress(comp, max_output_size=want)
                if len(raw) != want:
                    err = f"길이 불일치 {len(raw)} != {want}"
                    continue
                if hashlib.new(hname, raw).hexdigest() != cid:
                    err = f"해시 불일치 {cid}"
                    continue
                is_zero = not raw.strip(b"\0")
                if not is_zero:
                    for s, e in spans:
                        os.pwrite(fd, raw, s)
                return cid, len(comp), is_zero
            time.sleep(min(30, 2 ** attempt))
        raise RuntimeError(f"청크 실패 {cid}: {err}")

    with ThreadPoolExecutor(max_workers=a.threads) as ex:
        futs = [ex.submit(work, c) for c in todo]
        for fu in as_completed(futs):
            cid, clen, is_zero = fu.result()
            with lock:
                donef.write(cid + "\n")
                donef.flush()
                st["n"] += 1
                st["dl"] += clen
                st["zero"] += int(is_zero)
                if st["n"] % 1000 == 0 or st["n"] == len(todo):
                    el = time.time() - st["t0"]
                    rate = st["dl"] / el / 2**20 if el else 0
                    left = len(todo) - st["n"]
                    eta = (el / st["n"]) * left if st["n"] else 0
                    print(
                        f"[progress] {st['n']}/{len(todo)} dl={st['dl'] / 2**30:.2f}GiB "
                        f"{rate:.2f}MiB/s zero={st['zero']} elapsed={el / 60:.1f}m eta={eta / 60:.1f}m",
                        flush=True,
                    )
    os.fsync(fd)
    os.close(fd)
    donef.close()
    print("[download] 완료", flush=True)

    if a.sha256:
        h = hashlib.sha256()
        with open(a.out, "rb") as f:
            while True:
                b = f.read(16 * 2**20)
                if not b:
                    break
                h.update(b)
        got = h.hexdigest()
        ok = got.lower() == a.sha256.lower()
        print(f"[verify] image sha256={got} expected={a.sha256} -> {'OK' if ok else 'MISMATCH'}", flush=True)
        if not ok:
            sys.exit(2)
    print("[done]", flush=True)


if __name__ == "__main__":
    main()
