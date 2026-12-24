#!/usr/bin/env python3
"""opforge 外部算子参考包装器：字符数统计。

遵循 opforge 外部算子适配协议（docs/external-adapter.md）：
- 从 OPFORGE_INPUT_DIR 读取第一个常规输入文件。
- 将声明的输出 cc.json 写入 OPFORGE_OUTPUT_DIR。
- 退出码 0 成功；非 0 失败。

与 word_count.py 相互独立，可在同一并行分组内并发执行。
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
    stats = {"chars": len(text)}
    os.makedirs(output_dir, exist_ok=True)
    with open(os.path.join(output_dir, "cc.json"), "w", encoding="utf-8") as handle:
        json.dump(stats, handle)
    print("char_count: " + json.dumps(stats))
    return 0


if __name__ == "__main__":
    sys.exit(main())