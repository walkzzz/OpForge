#!/usr/bin/env python3
"""opforge 外部算子参考包装器：词数统计。

遵循 opforge 外部算子适配协议（docs/external-adapter.md）：
- 从环境变量 OPFORGE_INPUT_DIR 读取输入文件（取第一个常规文件）。
- 将声明的输出文件写入 OPFORGE_OUTPUT_DIR（此处为 wc.json）。
- 进程退出码 0 表示成功；非 0 表示失败。
- stdout/stderr 会被引擎捕获进运行日志。

本脚本不依赖任何第三方库，仅用 Python 标准库。
"""
import json
import os
import sys


def read_first_input(input_dir):
    for name in sorted(os.listdir(input_dir)):
        path = os.path.join(input_dir, name)
        if os.path.isfile(path):
            with open(path, "r", encoding="utf-8") as handle:
                return handle.read()
    return ""


def main():
    input_dir = os.environ.get("OPFORGE_INPUT_DIR", "")
    output_dir = os.environ.get("OPFORGE_OUTPUT_DIR", "")
    if not input_dir or not output_dir:
        print("missing OPFORGE_INPUT_DIR/OPFORGE_OUTPUT_DIR", file=sys.stderr)
        return 2
    text = read_first_input(input_dir)
    words = len(text.split())
    chars = len(text)
    lines = text.count("\n") + (1 if text and not text.endswith("\n") else 0)
    stats = {"words": words, "chars": chars, "lines": lines}
    os.makedirs(output_dir, exist_ok=True)
    with open(os.path.join(output_dir, "wc.json"), "w", encoding="utf-8") as handle:
        json.dump(stats, handle)
    print("word_count: " + json.dumps(stats))
    return 0


if __name__ == "__main__":
    sys.exit(main())