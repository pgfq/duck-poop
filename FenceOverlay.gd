extends Node2D

# 单块遮罩的绘制节点 —— 只干一件事：
#   画满窗半透明黑 + （可选）在指定内边缘画一条白线。
# 四块遮罩拼起来 = Windows 截图式框选：选区外变暗、选区明亮、白色选区框。
# 由 FenceArea 创建并挂到每块遮罩窗口，set_edge() 由外部驱动。

# 内边缘编号（与 FenceArea 的四窗口一一对应）：
#   0 = 不画（进入框选、尚未拖动时全屏暗）
#   1 = 底边画白线（Top 遮罩，其底边贴选区顶）
#   2 = 顶边画白线（Bottom 遮罩，其顶边贴选区底）
#   3 = 右边画白线（Left 遮罩，其右边贴选区左）
#   4 = 左边画白线（Right 遮罩，其左边贴选区右）
enum Edge { NONE, BOTTOM, TOP, RIGHT, LEFT }

var _edge: int = Edge.NONE

func set_edge(e: int) -> void:
	_edge = e
	queue_redraw()

func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	# 半透明黑遮罩（与透明小窗口测试验证通过的同款 alpha=0.35）
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.0, 0.0, 0.0, 0.35), true)
	# 选区内边缘白线（2px），四块拼成完整选区框
	var t: float = 2.0
	var c := Color(1.0, 1.0, 1.0, 0.95)
	match _edge:
		Edge.BOTTOM:
			draw_rect(Rect2(0.0, vp.y - t, vp.x, t), c, true)
		Edge.TOP:
			draw_rect(Rect2(0.0, 0.0, vp.x, t), c, true)
		Edge.RIGHT:
			draw_rect(Rect2(vp.x - t, 0.0, t, vp.y), c, true)
		Edge.LEFT:
			draw_rect(Rect2(0.0, 0.0, t, vp.y), c, true)
