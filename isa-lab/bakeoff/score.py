#!/usr/bin/env python3
"""Score bake-off results against Netflix's subtitles for the same 5-minute windows.

  python3 score.py clips results

Japanese: character error rate (CER) of each engine's Japanese transcript vs Netflix's Japanese
subtitles (lower is better). English: chrF (character n-gram F-score, 0-100, higher is better) of
each engine's English vs Netflix's English subtitles, plus speed from timings.tsv.
"""
import csv, os, re, sys, unicodedata

CLIP_SECONDS = 300


def read_srt(path, limit=CLIP_SECONDS):
    if not os.path.exists(path):
        return []
    cues = []
    for block in re.split(r"\n\s*\n", open(path, encoding="utf-8").read().strip()):
        lines = block.strip().splitlines()
        if len(lines) < 2 or "-->" not in lines[1]:
            continue
        h, m, s = lines[1].split("-->")[0].strip().replace(",", ".").split(":")
        start = int(h) * 3600 + int(m) * 60 + float(s)
        if start < limit:
            cues.append(" ".join(lines[2:]))
    return cues


def norm_ja(text):
    text = unicodedata.normalize("NFKC", text)
    text = re.sub(r"[（(][^）)]*[）)]", "", text)          # (speaker) / (sound) notes
    return re.sub(r"[\s\W_]+", "", text)                   # spaces and punctuation


def norm_en(text):
    text = re.sub(r"\[[^\]]*\]|\([^)]*\)", "", text)        # [music] (laughs)
    text = re.sub(r"^\s*-\s*", "", text, flags=re.M)
    return re.sub(r"\s+", " ", text).strip().lower()


def edit_distance(a, b):
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def chrf(hyp, ref, n=6, beta=2.0):
    def grams(s, k):
        s = s.replace(" ", "")
        out = {}
        for i in range(len(s) - k + 1):
            g = s[i:i + k]
            out[g] = out.get(g, 0) + 1
        return out
    precs, recs = [], []
    for k in range(1, n + 1):
        h, r = grams(hyp, k), grams(ref, k)
        if not h or not r:
            continue
        match = sum(min(c, r.get(g, 0)) for g, c in h.items())
        precs.append(match / sum(h.values()))
        recs.append(match / sum(r.values()))
    if not precs:
        return 0.0
    p, r = sum(precs) / len(precs), sum(recs) / len(recs)
    return 0.0 if p + r == 0 else 100 * (1 + beta**2) * p * r / (beta**2 * p + r)


def main(clips, results):
    names = sorted(f[:-4] for f in os.listdir(clips) if f.endswith(".wav"))
    engines = sorted(d for d in os.listdir(results) if os.path.isdir(os.path.join(results, d)))
    timings = {}
    tpath = os.path.join(results, "timings.tsv")
    if os.path.exists(tpath):
        for row in csv.DictReader(open(tpath), delimiter="\t"):
            timings[(row["engine"], row["clip"])] = row

    print(f"{'engine':18} {'JA CER %':>9} {'EN chrF':>8} {'lines':>6} {'speed (x real time)':>20}")
    for e in engines:
        cer_num = cer_den = 0
        chrf_scores, lines, audio, proc = [], 0, 0.0, 0.0
        for n in names:
            ref_ja = norm_ja("".join(read_srt(f"{clips}/{n}.ja.srt")))
            hyp_ja_cues = read_srt(f"{results}/{e}/{n}.ja.srt", limit=1e9)
            if hyp_ja_cues:
                hyp_ja = norm_ja("".join(hyp_ja_cues))
                cer_num += edit_distance(hyp_ja, ref_ja)
                cer_den += len(ref_ja)
            en_cues = read_srt(f"{results}/{e}/{n}.en.srt", limit=1e9)
            lines += len(en_cues)
            if en_cues:
                chrf_scores.append(chrf(norm_en(" ".join(en_cues)), norm_en(" ".join(read_srt(f"{clips}/{n}.en.srt")))))
            t = timings.get((e, n))
            if t:
                audio += float(t["audio_s"]); proc += float(t["asr_s"]) + float(t["translate_s"])
        cer = f"{100 * cer_num / cer_den:.1f}" if cer_den else "–"
        cf = f"{sum(chrf_scores) / len(chrf_scores):.1f}" if chrf_scores else "–"
        speed = f"{audio / proc:.0f}x" if proc else "–"
        print(f"{e:18} {cer:>9} {cf:>8} {lines:>6} {speed:>20}")
    ref_lines = sum(len(read_srt(f"{clips}/{n}.en.srt")) for n in names)
    print(f"{'netflix (reference)':18} {'0.0':>9} {'100.0':>8} {ref_lines:>6}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
