package dev.mojoaar.nenpi.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.mojoaar.nenpi.data.AppGraph
import dev.mojoaar.nenpi.data.AppSettings
import dev.mojoaar.nenpi.localization.Localization
import dev.mojoaar.nenpi.data.SecretAccounts
import dev.mojoaar.nenpi.domain.ProviderId
import dev.mojoaar.nenpi.ui.theme.LocalNenpi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun ProvidersScreen(
    graph: AppGraph,
    settings: AppSettings,
    loc: Localization,
    credentialRevision: Int,
    onCredentialsChanged: () -> Unit
) {
    val colors = LocalNenpi.current
    val scope = rememberCoroutineScope()
    val inputs = remember { mutableStateMapOf<ProviderId, String>() }
    val savedFlag = remember { mutableStateMapOf<ProviderId, Boolean>() }
    var hasKeyByProvider by remember { mutableStateOf<Map<ProviderId, Boolean>>(emptyMap()) }
    var orgInput by remember { mutableStateOf("") }
    LaunchedEffect(credentialRevision) {
        val (keys, org) = withContext(Dispatchers.IO) {
            ProviderId.ordered.associateWith { graph.credentials.hasKey(it) } to
                (graph.credentials.organizationID() ?: "")
        }
        hasKeyByProvider = keys
        orgInput = org
    }

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Text(loc.t("settings.providers"), fontSize = 26.sp, fontWeight = FontWeight.Bold, color = colors.text)
        Text(loc.t("settings.keysNote"), fontSize = 12.sp, color = colors.muted)
        ProviderId.ordered.forEach { provider ->
            val hasKey = hasKeyByProvider[provider] == true
            val enabled = provider in settings.enabledProviders
            Surface(
                shape = RoundedCornerShape(22.dp),
                color = colors.surface.copy(alpha = 0.9f),
                border = BorderStroke(1.dp, colors.outline),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(loc.t(provider.labelKey), fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = colors.text, modifier = Modifier.weight(1f))
                        Switch(
                            checked = enabled,
                            onCheckedChange = { value ->
                                scope.launch {
                                    graph.settings.setEnabled(provider, value)
                                    if (!value) graph.usage.removeCachedSnapshot(provider)
                                }
                            }
                        )
                    }
                    if (hasKey) {
                        Text(
                            "••••••••••••",
                            fontSize = 12.sp,
                            color = colors.muted,
                            modifier = Modifier.semantics { contentDescription = loc.t("settings.apiKey") }
                        )
                    }
                    OutlinedTextField(
                        value = inputs[provider] ?: "",
                        onValueChange = { inputs[provider] = it },
                        modifier = Modifier.fillMaxWidth(),
                        label = { Text(loc.t("settings.apiKey")) },
                        placeholder = { Text(keyHint(provider, loc)) },
                        visualTransformation = PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
                        singleLine = true
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Button(
                            onClick = {
                                val value = (inputs[provider] ?: "").trim()
                                if (value.isNotEmpty()) {
                                    scope.launch {
                                        withContext(Dispatchers.IO) {
                                            graph.secrets.save(SecretAccounts.forProvider(provider), value)
                                        }
                                        inputs[provider] = ""
                                        savedFlag[provider] = true
                                        onCredentialsChanged()
                                    }
                                }
                            },
                            enabled = !inputs[provider].isNullOrBlank()
                        ) { Text(loc.t("action.save")) }
                        if (hasKey) {
                            TextButton(onClick = {
                                scope.launch {
                                    withContext(Dispatchers.IO) {
                                        graph.secrets.delete(SecretAccounts.forProvider(provider))
                                        if (provider == ProviderId.OPEN_CODE_GO) graph.secrets.delete(SecretAccounts.OPEN_CODE_ORG_ID)
                                    }
                                    graph.usage.removeCachedSnapshot(provider)
                                    savedFlag[provider] = false
                                    onCredentialsChanged()
                                }
                            }) { Text(loc.t("action.remove")) }
                        }
                        if (savedFlag[provider] == true) {
                            Text(
                                "✓",
                                color = colors.green,
                                fontWeight = FontWeight.Bold,
                                modifier = Modifier.semantics { contentDescription = loc.t("action.save") }
                            )
                        }
                    }
                    if (provider == ProviderId.OPEN_CODE_GO) {
                        OutlinedTextField(
                            value = orgInput,
                            onValueChange = { orgInput = it },
                            modifier = Modifier.fillMaxWidth(),
                            label = { Text(loc.t("settings.organizationID")) },
                            singleLine = true
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = {
                                    val trimmed = orgInput.trim()
                                    scope.launch {
                                        withContext(Dispatchers.IO) {
                                            if (trimmed.isEmpty()) graph.secrets.delete(SecretAccounts.OPEN_CODE_ORG_ID)
                                            else graph.secrets.save(SecretAccounts.OPEN_CODE_ORG_ID, trimmed)
                                        }
                                        onCredentialsChanged()
                                    }
                                }
                            ) { Text(loc.t("action.save")) }
                        }
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
    }
}

private fun keyHint(provider: ProviderId, loc: Localization): String = when (provider) {
    ProviderId.COMMAND_CODE -> "COMMAND_CODE_API_KEY"
    ProviderId.OPEN_CODE_GO -> loc.t("settings.openCodeKey")
    ProviderId.DEEP_SEEK -> "DEEPSEEK_API_KEY"
}
