#!/usr/bin/env bash
cd "$(dirname "$0")" || exit 1
echo "=== 锈躯荒原 · macOS 启动 ==="
if command -v godot >/dev/null 2>&1; then
    echo "[INFO] 使用系统 Godot: $(which godot)"
    godot --path . --audio-driver Dummy 2>/dev/null || godot --path .
elif [ -f ./godot ]; then
    chmod +x ./godot 2>/dev/null
    ./godot --path .
elif [ -d "/Applications/Godot.app" ]; then
    "/Applications/Godot.app/Contents/MacOS/Godot" --path .
else
    echo "[ERROR] 未找到 Godot 4.6。"
    echo
    echo "请前往 https://godotengine.org/download 下载 Godot 4.6 标准版（Universal），"
    echo "放到 /Applications 目录，或放在本文件夹并重命名为 godot。"
    echo
    read -p "按回车键退出..."
fi
