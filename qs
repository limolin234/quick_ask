#!/usr/bin/env python3
"""Query Youdao for English words, or DeepSeek for everything else."""

import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request


WORD_PATTERN = re.compile(r"^[A-Za-z]+(?:[-'][A-Za-z]+)?$")
YOUDAO_API = "https://dict.youdao.com/jsonapi?q="
DEEPSEEK_API = os.environ.get(
    "DEEPSEEK_API_URL", "https://api.deepseek.com/chat/completions"
)
DEEPSEEK_MODEL = os.environ.get("DEEPSEEK_MODEL", "deepseek-v4-flash")
SYSTEM_PROMPT = (
    "你是一个简洁、准确的中文助手。直接回答用户问题；需要时给出清晰的步骤或代码，"
    "不要复述问题或添加无关客套话。"
)


def fetch_word(query: str):
    url = YOUDAO_API + urllib.parse.quote(query, safe="")
    request = urllib.request.Request(url, headers={"User-Agent": "qs-terminal/1.0"})
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            return json.load(response)
    except Exception as exc:
        raise RuntimeError(f'“{query}” 查询失败: {exc}') from exc


def returned_phrase(data):
    word = (data.get("ec", {}).get("word") or [{}])[0]
    return (
        word.get("return-phrase", {}).get("l", {}).get("i")
        or (data.get("simple", {}).get("word") or [{}])[0].get("return-phrase")
        or data.get("input")
    )


def is_exact_compound(query: str, data) -> bool:
    if "-" not in query and "'" not in query:
        return True
    phrase = returned_phrase(data)
    return isinstance(phrase, str) and phrase.casefold() == query.casefold()


def print_word(query: str, data) -> None:

    word = (data.get("ec", {}).get("word") or [{}])[0]
    found = returned_phrase(data) or query
    print(f"\033[1m{found}\033[0m", end="")
    phones = [word.get("ukphone"), word.get("usphone")]
    phones = list(dict.fromkeys(p for p in phones if isinstance(p, str) and p))
    print("  /" + "/  ".join(phones) + "/" if phones else "")

    meanings = []
    for item in word.get("trs", []):
        for translation in item.get("tr", []):
            value = translation.get("l", {}).get("i", [])
            meanings.extend(value if isinstance(value, list) else [value])
    for meaning in meanings[:12]:
        print("  " + str(meaning))

    examples = []
    for pair in data.get("blng_sents_part", {}).get("sentence-pair", []):
        examples.append((pair.get("sentence"), pair.get("sentence-translation")))
    for entry in data.get("collins", {}).get("collins_entries", []):
        for item in entry.get("entries", {}).get("entry", []):
            for translation in item.get("tran_entry", []):
                sentences = translation.get("pos_entry", {}).get("exam_sents", {})
                for sentence in sentences.get("sent", []):
                    examples.append((sentence.get("eng_sent"), sentence.get("chn_sent")))

    seen = set()
    examples = [
        (english, chinese)
        for english, chinese in examples
        if english and chinese and not (english in seen or seen.add(english))
    ]
    if examples:
        print("\n例句:")
        for english, chinese in examples[:3]:
            print("  " + english.replace("<b>", "").replace("</b>", ""))
            print("  " + chinese)


def ask_deepseek(user_input: str, api_key: str) -> None:
    payload = {
        "model": DEEPSEEK_MODEL,
        "messages": [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": user_input},
        ],
        "thinking": {"type": "disabled"},
        "stream": True,
    }
    request = urllib.request.Request(
        DEEPSEEK_API,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
            "Accept": "text/event-stream",
            "User-Agent": "qs-terminal/1.0",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            read_stream(response)
    except urllib.error.HTTPError as exc:
        try:
            detail = exc.read().decode("utf-8", errors="replace")
        except OSError:
            detail = str(exc)
        raise RuntimeError(f"HTTP {exc.code}: {detail}") from exc
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        raise RuntimeError(f"请求失败: {exc}") from exc


def read_stream(response) -> None:
    wrote_content = False
    for raw_line in response:
        line = raw_line.decode("utf-8", errors="replace").strip()
        if not line or not line.startswith("data:"):
            continue
        value = line[5:].strip()
        if value == "[DONE]":
            break
        try:
            event = json.loads(value)
        except json.JSONDecodeError as exc:
            raise RuntimeError(f"流式响应格式异常: {value}") from exc
        if "error" in event:
            raise RuntimeError(json.dumps(event["error"], ensure_ascii=False))
        try:
            content = event["choices"][0].get("delta", {}).get("content")
        except (KeyError, IndexError, TypeError) as exc:
            raise RuntimeError(f"响应格式异常: {json.dumps(event, ensure_ascii=False)}") from exc
        if content:
            if not isinstance(content, str):
                raise RuntimeError("响应中的 delta.content 不是文本")
            print(content, end="", flush=True)
            wrote_content = True
    if wrote_content:
        print()


def print_help() -> None:
    print("用法: qs <英文单词... | 问题>")
    print("      命令 | qs [问题]")
    print("示例: qs hello world")
    print("      qs 解释一下 TCP 和 UDP 的区别")
    print("      ls -l | qs 这些都是什么")
    print("有管道内容时直接调用 DeepSeek，省略问题时默认解释管道内容。")


def main() -> int:
    args = sys.argv[1:]
    if args and args[0] in ("-h", "--help"):
        print_help()
        return 0

    piped = ""
    if sys.stdin is not None and not sys.stdin.isatty():
        try:
            piped = sys.stdin.read()
        except (OSError, UnicodeError) as exc:
            print(f"qs: 读取标准输入失败: {exc}", file=sys.stderr)
            return 1

    user_input = " ".join(args)
    if piped.strip():
        if not piped.endswith("\n"):
            piped += "\n"
        question = user_input.strip() or "请解释这段管道内容。"
        user_input = f"[管道内容：\n{piped}]\n\n用户问题：{question}"
    elif not args:
        print_help()
        return 2
    elif all(WORD_PATTERN.fullmatch(arg) for arg in args):
        try:
            results = [fetch_word(word) for word in args]
        except RuntimeError as exc:
            print(f"qs: {exc}", file=sys.stderr)
            return 1
        if all(is_exact_compound(word, data) for word, data in zip(args, results)):
            for index, (word, data) in enumerate(zip(args, results)):
                if index:
                    print()
                print_word(word, data)
            return 0

    api_key = os.environ.get("DEEPSEEK_API_KEY")
    if not api_key:
        print("qs: 未设置 DEEPSEEK_API_KEY", file=sys.stderr)
        return 2
    try:
        ask_deepseek(user_input, api_key)
    except RuntimeError as exc:
        print(f"qs: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
