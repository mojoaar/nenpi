package dev.mojoaar.nenpi

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import dev.mojoaar.nenpi.ui.NenpiApp

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val graph = (application as NenpiApplication).graph
        setContent { NenpiApp(graph) }
    }
}
