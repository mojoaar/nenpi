package dev.mojoaar.nenpi

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import dev.mojoaar.nenpi.ui.NenpiApp
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val graph = (application as NenpiApplication).graph
        val initialSettings = runBlocking { graph.settings.settings.first() }
        setContent { NenpiApp(graph, initialSettings) }
    }
}
