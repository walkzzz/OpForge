#!/usr/bin/env python3
"""opforge 外部算子参考包装器：合并上游 JSON 统计。

遵循 opforge 外部算子适配协议（docs/external-adapter.md）：
- 从 OPFORGE_INPUT_DIR 读取所有上游输出文件（wc.json/cc.json）。
- 将合并结果 merged.json 写入 OPFORGE_OUTPUT_DIR。
- 退出码 0 成功；非 0 失败。

作为菱形 DAG 的汇聚步骤，与上游两个独立 Python 算子构成并行分组。
"""
import json
import os
import sys


def main():
    input_dir = os.environ.get("OPFORGE_INPUT_DIR", "")
    output_dir = os.environ.get("OPFORGE_OUTPUT_DIR", "")
    if not input_dir or not output_dir:
        print("missing OPFORGE_INPUT_DIR/OPFORGE_OUTPUT_DIR", file=sys.stderr)
        return 2
    combined = {}
    for name in sorted(os.listdir(input_dir)):
        path = os.path.join(input_dir, name)
        if not os.path.isfile(path):
            continue
        with open(path, "r", encoding="utf-8") as handle:
            raw = handle.read()
        try:
            combined[name] = json.loads(raw)
        except ValueError:
            combined[name] = raw
    os.makedirs(output_dir, exist_ok=True)
    with open(os.path.join(output_dir, "merged.json"), "w", encoding="utf-8") as handle:
        json.dump(combined, handle)
    print("merge_stats: " + json.dumps(combined))
    return 0


if __name__ == "__main__":
    sys.exit(main())