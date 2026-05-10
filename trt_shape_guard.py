"""TRT 输入尺寸兜底。"""

import vapoursynth as vs
from vapoursynth import core

__all__ = ["ensure_trt_min_shape"]


def ensure_trt_min_shape(clip: vs.VideoNode, minimum: int = 384) -> vs.VideoNode:
	if clip.width >= minimum and clip.height >= minimum:
		return clip

	scale = max(minimum / clip.width, minimum / clip.height)
	width = max(minimum, int(round(clip.width * scale)))
	height = max(minimum, int(round(clip.height * scale)))
	if width % 2:
		width += 1
	if height % 2:
		height += 1

	return core.resize.Bilinear(clip=clip, width=width, height=height)
