package cn.lvpai.practice

/** Use the space left after display cutouts and system bars, in dp. */
internal class HomeLayout(width:Float, height:Float) {
    val wide = (width >= 720f && width >= height * .94f) || (width >= 560f && height < 550f)

    // Preserve phone control sizes in split screen. Both axes must have room to grow.
    val scale = when {
        wide -> minOf(width / 900f, height / 640f)
        width >= 600f -> minOf(width / 480f, height / 840f)
        else -> 1f
    }.coerceIn(1f, 1.6f)
}
