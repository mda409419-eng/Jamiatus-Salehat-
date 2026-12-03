package com.jamiatussalehat.app

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val JamiatusColors = lightColorScheme(
    primary = Color(0xFF075638),
    onPrimary = Color(0xFFFFFFFF),
    secondary = Color(0xFFC7A45D),
    onSecondary = Color(0xFF203B2B),
    background = Color(0xFFFFFAF0),
    onBackground = Color(0xFF234433),
    surface = Color(0xFFFFFEFA),
    onSurface = Color(0xFF234433),
    surfaceVariant = Color(0xFFE9EEE2),
    onSurfaceVariant = Color(0xFF657367)
)

@Composable
fun JamiatusTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = JamiatusColors, content = content)
}
