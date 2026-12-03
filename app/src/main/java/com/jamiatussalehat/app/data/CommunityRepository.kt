package com.jamiatussalehat.app.data

import io.github.jan.supabase.auth.auth
import io.github.jan.supabase.auth.providers.builtin.Email
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.query.filter.*
import io.github.jan.supabase.storage.storage
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class MemberProfile(
    val id: String,
    @SerialName("full_name") val fullName: String,
    val username: String? = null,
    @SerialName("approval_status") val approvalStatus: String = "pending"
)

@Serializable
data class NewMemberProfile(
    val id: String,
    @SerialName("full_name") val fullName: String,
    val username: String,
    @SerialName("approval_status") val approvalStatus: String = "pending"
)

@Serializable
data class CommunityPost(
    val id: String,
    @SerialName("user_id") val userId: String,
    val body: String? = null,
    @SerialName("media_url") val mediaUrl: String? = null,
    @SerialName("media_type") val mediaType: String? = null,
    @SerialName("created_at") val createdAt: String? = null
)

object CommunityRepository {
    private val client get() = SupabaseProvider.client

    suspend fun signIn(email: String, password: String) {
        client.auth.signInWith(Email) {
            this.email = email.trim()
            this.password = password
        }
    }

    suspend fun signUp(fullName: String, email: String, password: String): Boolean {
        client.auth.signUpWith(Email) {
            this.email = email.trim()
            this.password = password
        }
        val id = client.auth.currentSessionOrNull()?.user?.id ?: return false
        ensureProfile(id, fullName)
        return true
    }

    suspend fun currentUserId(): String? =
        client.auth.currentSessionOrNull()?.user?.id

    suspend fun signOut() {
        client.auth.signOut()
    }

    suspend fun ensureProfile(userId: String, fullName: String) {
        val existing = client.from("profiles")
            .select { filter { eq("id", userId) } }
            .decodeList<MemberProfile>()
            .firstOrNull()
        if (existing == null) {
            val safeUsername = "member_" + userId.replace("-", "").take(12)
            client.from("profiles").insert(
                NewMemberProfile(
                    id = userId,
                    fullName = fullName.trim().ifBlank { "Member" },
                    username = safeUsername
                )
            )
        }
    }

    suspend fun getProfile(userId: String): MemberProfile? =
        client.from("profiles")
            .select { filter { eq("id", userId) } }
            .decodeList<MemberProfile>()
            .firstOrNull()

    suspend fun getFeed(): List<CommunityPost> =
        client.from("posts").select().decodeList<CommunityPost>()

    suspend fun publishPost(userId: String, body: String) {
        client.from("posts").insert(NewCommunityPost(userId = userId, body = body))
    }

    suspend fun uploadCommunityMedia(userId: String, file: java.io.File, mimeType: String, folder: String): String {
        require(file.length() in 1..(100L * 1024L * 1024L)) { "Media file must be between 1 byte and 100 MB." }
        require(mimeType in setOf("image/jpeg", "image/png", "image/webp", "video/mp4")) {
            "Only JPG, PNG, WEBP images and MP4 videos are allowed."
        }
        val extension = when (mimeType) {
            "image/jpeg" -> "jpg"
            "image/png" -> "png"
            "image/webp" -> "webp"
            else -> "mp4"
        }
        val path = "$userId/$folder/${java.util.UUID.randomUUID()}.$extension"
        client.storage.from("community-media").upload(path, file.readBytes()) { upsert = false }
        return path
    }

    suspend fun publishPostWithMedia(userId: String, body: String, mediaPath: String?, mediaType: String?) {
        client.from("posts").insert(
            NewCommunityPost(userId = userId, body = body, mediaUrl = mediaPath, mediaType = mediaType)
        )
    }

    suspend fun publishStoryWithMedia(userId: String, body: String, mediaPath: String?, mediaType: String?) {
        client.from("stories").insert(
            NewCommunityStory(
                userId = userId,
                body = body,
                mediaUrl = mediaPath,
                mediaType = mediaType,
                expiresAt = java.time.Instant.now().plusSeconds(86400).toString()
            )
        )
    }

    suspend fun getStories(): List<CommunityStory> =
        client.from("stories").select().decodeList<CommunityStory>()

    suspend fun publishStory(userId: String, body: String) {
        client.from("stories").insert(
            NewCommunityStory(
                userId = userId,
                body = body,
                expiresAt = java.time.Instant.now().plusSeconds(86400).toString()
            )
        )
    }

    suspend fun getApprovedMembers(exceptUserId: String): List<MemberProfile> =
        client.from("profiles").select().decodeList<MemberProfile>()
            .filter { it.approvalStatus == "approved" && it.id != exceptUserId }

    suspend fun getConversation(userId: String, otherUserId: String): List<CommunityMessage> {
        val sent = client.from("messages").select {
            filter {
                eq("sender_id", userId)
                eq("receiver_id", otherUserId)
            }
        }.decodeList<CommunityMessage>()
        val received = client.from("messages").select {
            filter {
                eq("sender_id", otherUserId)
                eq("receiver_id", userId)
            }
        }.decodeList<CommunityMessage>()
        return (sent + received).distinctBy { it.id }.sortedBy { it.createdAt }
    }

    suspend fun sendMessage(senderId: String, receiverId: String, body: String) {
        client.from("messages").insert(
            NewCommunityMessage(senderId = senderId, receiverId = receiverId, body = body.trim())
        )
    }
}


@Serializable
data class NewCommunityPost(
    @SerialName("user_id") val userId: String,
    val body: String? = null,
    @SerialName("media_url") val mediaUrl: String? = null,
    @SerialName("media_type") val mediaType: String? = null
)

@Serializable
data class CommunityStory(
    val id: String,
    @SerialName("user_id") val userId: String,
    val body: String? = null,
    @SerialName("media_url") val mediaUrl: String? = null,
    @SerialName("media_type") val mediaType: String? = null,
    @SerialName("expires_at") val expiresAt: String
)

@Serializable
data class CommunityMessage(
    val id: String,
    @SerialName("sender_id") val senderId: String,
    @SerialName("receiver_id") val receiverId: String,
    val body: String,
    @SerialName("created_at") val createdAt: String
)

@Serializable
data class NewCommunityMessage(
    @SerialName("sender_id") val senderId: String,
    @SerialName("receiver_id") val receiverId: String,
    val body: String
)


@Serializable
data class NewCommunityStory(
    @SerialName("user_id") val userId: String,
    val body: String? = null,
    @SerialName("media_url") val mediaUrl: String? = null,
    @SerialName("media_type") val mediaType: String? = null,
    @SerialName("expires_at") val expiresAt: String
)
