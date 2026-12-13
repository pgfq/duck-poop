#!/bin/bash
# duck-poop macOS 启动脚本（仓库内版：脚本所在目录即项目根）
# 只干一件事：找到 Godot 4.7，用它打开当前项目

cd "$(dirname "$0")" || exit 1
PROJECT="$(pwd)"

if [ -n "$GODOT_PATH" ] && [ -x "$GODOT_PATH" ]; then
	GODOT="$GODOT_PATH"
else
	GODOT=""
	for c in \
		"./Godot" \
		"./Godot.app/Contents/MacOS/Godot" \
		"./Godot_v4.7.2-stable_macos.universal.app/Contents/MacOS/Godot_v4.7.2-stable_macos.universal" \
		"/Applications/Godot.app/Contents/MacOS/Godot" \
		"/Applications/Godot_v4.7.2-stable_macos.universal.app/Contents/MacOS/Godot_v4.7.2-stable_macos.universal"; do
		if [ -x "$c" ]; then GODOT="$c"; break; fi
	done
	if [ -z "$GODOT" ]; then
		GODOT="$(command -v godot4 2>/dev/null || command -v godot 2>/dev/null)"
	fi
fi

if [ -z "$GODOT" ] || [ ! -x "$GODOT" ]; then
	echo "未找到 Godot 4.7。"
	echo "请二选一："
	echo "  1) 把 Mac 版 Godot 放到本文件夹，或拖进 /Applications"
	echo "  2) 终端运行：GODOT_PATH=/你的路径/Godot bash 启动桌宠.command"
	echo "Godot 下载地址：https://godotengine.org/download/macos/"
	read -r -p "按回车关闭..." _
	exit 1
fi

echo "使用 Godot: $GODOT"
echo "项目路径: $PROJECT"
exec "$GODOT" --path "$PROJECT" "$@"
