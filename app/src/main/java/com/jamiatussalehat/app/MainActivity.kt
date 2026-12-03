package com.jamiatussalehat.app

import android.os.Bundle
import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.ui.platform.LocalContext
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChatBubbleOutline
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.PersonOutline
import androidx.compose.material.icons.filled.VideoLibrary
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.jamiatussalehat.app.data.CommunityPost
import com.jamiatussalehat.app.data.CommunityRepository
import com.jamiatussalehat.app.data.MemberProfile
import com.jamiatussalehat.app.data.SupabaseProvider
import io.github.jan.supabase.realtime.PostgresAction
import kotlinx.coroutines.launch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { JamiatusTheme { JamiatusRoot() } }
    }
}

@Composable
private fun JamiatusRoot() {
    val scope = rememberCoroutineScope()
    var userId by remember { mutableStateOf<String?>(null) }
    var profile by remember { mutableStateOf<MemberProfile?>(null) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }

    suspend fun loadMember(id: String) {
        userId = id
        profile = CommunityRepository.getProfile(id)
        if (profile == null) {
            CommunityRepository.ensureProfile(id, "Member")
            profile = CommunityRepository.getProfile(id)
        }
    }

    LaunchedEffect(Unit) {
        try {
            val id = CommunityRepository.currentUserId()
            if (id != null) loadMember(id)
        } catch (e: Exception) {
            error = e.message ?: "Could not restore your session."
        } finally {
            loading = false
        }
    }

    if (loading) {
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            CircularProgressIndicator()
            Text("Jamiatus Salehat")
        }
    } else if (userId == null) {
        AuthScreen(
            onSignIn = { email, password ->
                scope.launch {
                    loading = true
                    error = null
                    try {
                        CommunityRepository.signIn(email, password)
                        val id = CommunityRepository.currentUserId()
                        if (id == null) error = "Sign-in complete nahi hua. Email verification check karein."
                        else loadMember(id)
                    } catch (e: Exception) {
                        error = e.message ?: "Sign-in failed."
                    } finally { loading = false }
                }
            },
            onSignUp = { name, email, password ->
                scope.launch {
                    loading = true
                    error = null
                    try {
                        val active = CommunityRepository.signUp(name, email, password)
                        val id = CommunityRepository.currentUserId()
                        if (active && id != null) loadMember(id)
                        else error = "Account create ho gaya. Email verify karke phir sign in karein."
                    } catch (e: Exception) {
                        error = e.message ?: "Account create nahi hua."
                    } finally { loading = false }
                }
            },
            loading = loading,
            error = error
        )
    } else {
        val currentProfile = profile
        if (currentProfile?.approvalStatus != "approved") {
            PendingApprovalScreen(
                name = currentProfile?.fullName ?: "Member",
                status = currentProfile?.approvalStatus ?: "pending",
                onSignOut = {
                    scope.launch {
                        CommunityRepository.signOut()
                        userId = null
                        profile = null
                    }
                }
            )
        } else {
            CommunityApp(
                userId = userId!!,
                profile = currentProfile,
                onSignOut = {
                    scope.launch {
                        CommunityRepository.signOut()
                        userId = null
                        profile = null
                    }
                }
            )
        }
    }
}

@Composable
private fun AuthScreen(
    onSignIn: (String, String) -> Unit,
    onSignUp: (String, String, String) -> Unit,
    loading: Boolean,
    error: String?
) {
    var isRegister by remember { mutableStateOf(false) }
    var name by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }

    Column(
        modifier = Modifier.fillMaxSize().padding(horizontal = 24.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text("جامعۃ الصالحات", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
        Text("Jamiatus Salehat", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.size(8.dp))
        Text(if (isRegister) "Create your member account" else "Sign in to your account", color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.size(22.dp))
        if (isRegister) {
            OutlinedTextField(name, { name = it }, modifier = Modifier.fillMaxWidth(), label = { Text("Full name") }, singleLine = true)
            Spacer(Modifier.size(10.dp))
        }
        OutlinedTextField(email, { email = it }, modifier = Modifier.fillMaxWidth(), label = { Text("Email address") }, singleLine = true)
        Spacer(Modifier.size(10.dp))
        OutlinedTextField(password, { password = it }, modifier = Modifier.fillMaxWidth(), label = { Text("Password") }, visualTransformation = PasswordVisualTransformation(), singleLine = true)
        Spacer(Modifier.size(16.dp))
        Button(
            onClick = { if (isRegister) onSignUp(name, email, password) else onSignIn(email, password) },
            enabled = !loading && email.isNotBlank() && password.length >= 8 && (!isRegister || name.isNotBlank()),
            modifier = Modifier.fillMaxWidth()
        ) {
            if (loading) CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
            else Text(if (isRegister) "Create account" else "Sign in")
        }
        TextButton(onClick = { isRegister = !isRegister }) {
            Text(if (isRegister) "Already registered? Sign in" else "New member? Create account")
        }
        if (error != null) Text(error, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall)
        Text("New accounts require administrator approval before community access.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun PendingApprovalScreen(name: String, status: String, onSignOut: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxSize().padding(28.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text("Assalamu Alaikum, $name", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Spacer(Modifier.size(12.dp))
        Text(
            if (status == "rejected") "Your membership request was not approved. Please contact the administrator."
            else "Your account is waiting for administrator approval. You can sign in again later; your account is safe.",
            style = MaterialTheme.typography.bodyLarge
        )
        Spacer(Modifier.size(18.dp))
        TextButton(onClick = onSignOut) { Text("Sign out") }
    }
}

private data class TabItem(val label: String, val icon: androidx.compose.ui.graphics.vector.ImageVector)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CommunityApp(userId: String, profile: MemberProfile, onSignOut: () -> Unit) {
    val tabs = listOf(
        TabItem("Home", Icons.Default.Home),
        TabItem("Reels", Icons.Default.VideoLibrary),
        TabItem("Messages", Icons.Default.ChatBubbleOutline),
        TabItem("Profile", Icons.Default.PersonOutline)
    )
    var selectedTab by remember { mutableIntStateOf(0) }
    Scaffold(
        topBar = { TopAppBar(title = { Text("Jamiatus Salehat", fontWeight = FontWeight.SemiBold) }) },
        bottomBar = {
            NavigationBar {
                tabs.forEachIndexed { index, tab ->
                    NavigationBarItem(
                        selected = selectedTab == index,
                        onClick = { selectedTab = index },
                        icon = { Icon(tab.icon, contentDescription = tab.label) },
                        label = { Text(tab.label) }
                    )
                }
            }
        }
    ) { padding ->
        when (selectedTab) {
            0 -> FeedScreen(userId, Modifier.padding(padding))
            1 -> ReelsScreen(Modifier.padding(padding))
            2 -> MessagesScreen(userId, Modifier.padding(padding))
            else -> ProfileScreen(profile, onSignOut, Modifier.padding(padding))
        }
    }
}

@Composable
private fun FeedScreen(userId: String, modifier: Modifier = Modifier) {
    val posts = remember { mutableStateListOf<CommunityPost>() }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var draft by remember { mutableStateOf("") }
    var storyDraft by remember { mutableStateOf("") }
    var publishing by remember { mutableStateOf(false) }
    var stories by remember { mutableStateOf(0) }
    var selectedPostMedia by remember { mutableStateOf<Uri?>(null) }
    var selectedStoryMedia by remember { mutableStateOf<Uri?>(null) }
    var postMediaName by remember { mutableStateOf<String?>(null) }
    var storyMediaName by remember { mutableStateOf<String?>(null) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val postPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        selectedPostMedia = uri
        postMediaName = uri?.lastPathSegment
    }
    val storyPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        selectedStoryMedia = uri
        storyMediaName = uri?.lastPathSegment
    }
    LaunchedEffect(Unit) {
        try {
            posts.clear()
            posts.addAll(CommunityRepository.getFeed())
        } catch (e: Exception) {
            error = e.message ?: "Could not load feed."
        }
        try { stories = CommunityRepository.getStories().size } catch (_: Exception) { }
        loading = false
    }
    if (loading) {
        Column(modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) { CircularProgressIndicator() }
    } else if (error != null) {
        Column(modifier.fillMaxSize().padding(20.dp), verticalArrangement = Arrangement.Center) {
            Text("Feed load nahi hua", style = MaterialTheme.typography.titleLarge)
            Text(error!!, color = MaterialTheme.colorScheme.error)
        }
    } else {
        LazyColumn(modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            item {
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(14.dp)) {
                        Text("Stories · $stories active", fontWeight = FontWeight.SemiBold)
                        Spacer(Modifier.size(8.dp))
                        OutlinedTextField(draft, { draft = it }, modifier = Modifier.fillMaxWidth(), label = { Text("Share a post") })
                        TextButton(onClick = {
                            postPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo))
                        }) { Text(postMediaName?.let { "Selected: $it" } ?: "Choose photo or video") }
                        Button(
                            onClick = {
                                scope.launch {
                                    publishing = true
                                    try {
                                        val media = selectedPostMedia?.let { uri ->
                                            val (file, mime) = withContext(Dispatchers.IO) { copyPickedMedia(context, uri) }
                                            try {
                                                val path = CommunityRepository.uploadCommunityMedia(userId, file, mime, "posts")
                                                path to if (mime.startsWith("video/")) "video" else "image"
                                            } finally { file.delete() }
                                        }
                                        CommunityRepository.publishPostWithMedia(userId, draft, media?.first, media?.second)
                                        draft = ""
                                        selectedPostMedia = null
                                        postMediaName = null
                                        posts.clear()
                                        posts.addAll(CommunityRepository.getFeed())
                                    } catch (e: Exception) { error = e.message }
                                    finally { publishing = false }
                                }
                            },
                            enabled = (draft.isNotBlank() || selectedPostMedia != null) && !publishing
                        ) { Text(if (publishing) "Publishing…" else "Publish post") }
                        Spacer(Modifier.size(8.dp))
                        OutlinedTextField(storyDraft, { storyDraft = it }, modifier = Modifier.fillMaxWidth(), label = { Text("Write a 24-hour story") })
                        TextButton(onClick = {
                            storyPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo))
                        }) { Text(storyMediaName?.let { "Selected: $it" } ?: "Choose story photo or video") }
                        TextButton(onClick = {
                            scope.launch {
                                try {
                                    val media = selectedStoryMedia?.let { uri ->
                                        val (file, mime) = withContext(Dispatchers.IO) { copyPickedMedia(context, uri) }
                                        try {
                                            val path = CommunityRepository.uploadCommunityMedia(userId, file, mime, "stories")
                                            path to if (mime.startsWith("video/")) "video" else "image"
                                        } finally { file.delete() }
                                    }
                                    CommunityRepository.publishStoryWithMedia(userId, storyDraft, media?.first, media?.second)
                                    storyDraft = ""
                                    selectedStoryMedia = null
                                    storyMediaName = null
                                    stories = CommunityRepository.getStories().size
                                } catch (e: Exception) { error = e.message }
                            }
                        }, enabled = (storyDraft.isNotBlank() || selectedStoryMedia != null) && !publishing) { Text("Publish story") }
                    }
                }
            }
            if (posts.isEmpty()) item { Text("No posts yet. Be the first to share.", modifier = Modifier.padding(16.dp)) }
            items(posts, key = { it.id }) { post ->
                Card(modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(18.dp)) {
                    Column(Modifier.padding(16.dp)) {
                        Text("Community member", fontWeight = FontWeight.SemiBold)
                        if (!post.body.isNullOrBlank()) {
                            Spacer(Modifier.size(6.dp))
                            Text(post.body)
                        }
                        if (!post.mediaUrl.isNullOrBlank()) {
                            Spacer(Modifier.size(8.dp))
                            Text("Media attached: " + (post.mediaType ?: "file"), color = MaterialTheme.colorScheme.primary)
                        }
                    }
                }
            }
        }
    }
}


private suspend fun copyPickedMedia(context: Context, uri: Uri): Pair<File, String> {
    val resolver = context.contentResolver
    val mime = resolver.getType(uri) ?: throw IllegalArgumentException("Could not identify this media type.")
    require(mime in setOf("image/jpeg", "image/png", "image/webp", "video/mp4")) {
        "Only JPG, PNG, WEBP images and MP4 videos are allowed."
    }
    resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { cursor ->
        if (cursor.moveToFirst()) {
            val index = cursor.getColumnIndex(OpenableColumns.SIZE)
            if (index >= 0 && !cursor.isNull(index)) {
                require(cursor.getLong(index) <= 100L * 1024L * 1024L) { "Media file must be 100 MB or smaller." }
            }
        }
    }
    val extension = when (mime) {
        "image/jpeg" -> ".jpg"
        "image/png" -> ".png"
        "image/webp" -> ".webp"
        else -> ".mp4"
    }
    val temp = File.createTempFile("jamiatus_media_", extension, context.cacheDir)
    try {
        resolver.openInputStream(uri)?.use { input ->
            temp.outputStream().use { output ->
                val buffer = ByteArray(64 * 1024)
                var total = 0L
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    total += read
                    require(total <= 100L * 1024L * 1024L) { "Media file must be 100 MB or smaller." }
                    output.write(buffer, 0, read)
                }
            }
        } ?: throw IllegalArgumentException("Could not open the selected media.")
        return temp to mime
    } catch (e: Exception) {
        temp.delete()
        throw e
    }
}

@Composable
private fun ReelsScreen(modifier: Modifier = Modifier) {
    val reels = remember { mutableStateListOf<CommunityPost>() }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) {
        try { reels.addAll(CommunityRepository.getFeed().filter { it.mediaType == "video" }) }
        catch (e: Exception) { error = e.message }
        finally { loading = false }
    }
    if (loading) Column(modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) { CircularProgressIndicator() }
    else if (error != null) Text(error!!, modifier = modifier.padding(20.dp), color = MaterialTheme.colorScheme.error)
    else if (reels.isEmpty()) PlaceholderScreen("Reels", "Abhi koi video reel available nahi hai.")
    else LazyColumn(modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        items(reels, key = { it.id }) { post ->
            Card(Modifier.fillMaxWidth()) { Column(Modifier.padding(16.dp)) {
                Text("Community Reel", fontWeight = FontWeight.SemiBold)
                Text(post.body ?: "Video")
                Text("Video media saved in community storage.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            } }
        }
    }
}

@Composable
private fun MessagesScreen(userId: String, modifier: Modifier = Modifier) {
    val scope = rememberCoroutineScope()
    var members by remember { mutableStateOf<List<MemberProfile>>(emptyList()) }
    var selected by remember { mutableStateOf<MemberProfile?>(null) }
    var messages by remember { mutableStateOf<List<com.jamiatussalehat.app.data.CommunityMessage>>(emptyList()) }
    var draft by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        try { members = CommunityRepository.getApprovedMembers(userId) }
        catch (e: Exception) { error = e.message }
        finally { loading = false }
    }

    LaunchedEffect(userId, selected?.id) {
        val activeMember = selected ?: return@LaunchedEffect
        val channel = SupabaseProvider.client.channel("native-chat-$"+"userId-$"+"{activeMember.id}")
        try {
            val changes = channel.postgresChangeFlow<PostgresAction.Insert>(schema = "public") {
                table = "messages"
            }
            channel.subscribe()
            changes.collect {
                messages = CommunityRepository.getConversation(userId, activeMember.id)
            }
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            error = e.message ?: "Realtime chat connection failed."
        } finally {
            try { channel.unsubscribe() } catch (_: Exception) { }
        }
    }
    Column(modifier.fillMaxSize().padding(16.dp)) {
        Text("Messages", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        if (selected == null) {
            Text("Choose a member to start a private chat.")
            if (loading) CircularProgressIndicator()
            LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(members, key = { it.id }) { member ->
                    Card(Modifier.fillMaxWidth(), onClick = { selected = member; scope.launch { try { messages = CommunityRepository.getConversation(userId, member.id) } catch (e: Exception) { error = e.message } } }) {
                        Text(member.fullName, Modifier.padding(16.dp), fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { selected = null }) { Text("Back") }
                Text(selected!!.fullName, fontWeight = FontWeight.Bold)
            }
            LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(messages, key = { it.id }) { message ->
                    Card(Modifier.fillMaxWidth()) { Text(message.body, Modifier.padding(12.dp)) }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                OutlinedTextField(draft, { draft = it }, modifier = Modifier.weight(1f), label = { Text("Message") })
                Button(onClick = { scope.launch { val text = draft.trim(); if (text.isNotEmpty()) try { CommunityRepository.sendMessage(userId, selected!!.id, text); draft = ""; messages = CommunityRepository.getConversation(userId, selected!!.id) } catch (e: Exception) { error = e.message } } }, enabled = draft.isNotBlank()) { Text("Send") }
            }
        }
        if (error != null) Text(error!!, color = MaterialTheme.colorScheme.error)
    }
}

@Composable
private fun ProfileScreen(profile: MemberProfile, onSignOut: () -> Unit, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.Center) {
        Text(profile.fullName, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Text("@${profile.username ?: "member"}", color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.size(20.dp))
        Button(onClick = onSignOut) { Text("Sign out") }
    }
}

@Composable
private fun PlaceholderScreen(title: String, message: String) {
    Column(
        modifier = Modifier.fillMaxSize().padding(24.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text(title, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
        Spacer(Modifier.size(12.dp))
        Text(message, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
