class UserProfile {
  final String id;
  final String username;
  final String userCode;
  final String email;
  final String fullName;
  final String bio;
  final String avatarUrl;
  final String jobTitle;
  final String companyName;
  final String siteLocation;
  final List<String> certifications;
  final String accountTier;
  final bool isVerified;
  final int followersCount;
  final int followingCount;
  final int friendsCount;
  final int postsCount;
  final bool isFollowing;
  final bool isOnline;
  final String friendshipStatus; // none, pending_sent, pending_received, accepted

  const UserProfile({
    required this.id,
    required this.username,
    this.userCode = '',
    this.email = '',
    required this.fullName,
    this.bio = '',
    this.avatarUrl = '',
    this.jobTitle = '',
    this.companyName = '',
    this.siteLocation = '',
    this.certifications = const [],
    this.accountTier = 'free',
    this.isVerified = false,
    this.followersCount = 0,
    this.followingCount = 0,
    this.friendsCount = 0,
    this.postsCount = 0,
    this.isFollowing = false,
    this.isOnline = false,
    this.friendshipStatus = 'none',
  });

  UserProfile copyWith({
    String? userCode,
    String? fullName,
    String? bio,
    String? avatarUrl,
    String? jobTitle,
    String? companyName,
    String? siteLocation,
    List<String>? certifications,
    int? followersCount,
    int? followingCount,
    int? friendsCount,
    int? postsCount,
    bool? isFollowing,
    bool? isOnline,
    String? friendshipStatus,
  }) {
    return UserProfile(
      id: id,
      username: username,
      userCode: userCode ?? this.userCode,
      email: email,
      fullName: fullName ?? this.fullName,
      bio: bio ?? this.bio,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      jobTitle: jobTitle ?? this.jobTitle,
      companyName: companyName ?? this.companyName,
      siteLocation: siteLocation ?? this.siteLocation,
      certifications: certifications ?? this.certifications,
      accountTier: accountTier,
      isVerified: isVerified,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
      friendsCount: friendsCount ?? this.friendsCount,
      postsCount: postsCount ?? this.postsCount,
      isFollowing: isFollowing ?? this.isFollowing,
      isOnline: isOnline ?? this.isOnline,
      friendshipStatus: friendshipStatus ?? this.friendshipStatus,
    );
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      userCode: (json['user_code'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      bio: (json['bio'] ?? '').toString(),
      avatarUrl: (json['avatar_url'] ?? '').toString(),
      jobTitle: (json['job_title'] ?? '').toString(),
      companyName: (json['company_name'] ?? '').toString(),
      siteLocation: (json['site_location'] ?? '').toString(),
      certifications: (json['certifications'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      accountTier: (json['account_tier'] ?? 'free').toString(),
      isVerified: json['is_verified'] == true,
      followersCount: (json['followers_count'] as num?)?.toInt() ?? 0,
      followingCount: (json['following_count'] as num?)?.toInt() ?? 0,
      friendsCount: (json['friends_count'] as num?)?.toInt() ?? 0,
      postsCount: (json['posts_count'] as num?)?.toInt() ?? 0,
      isFollowing: json['is_following'] == true,
      isOnline: json['is_online'] == true,
      friendshipStatus: (json['friendship_status'] ?? 'none').toString(),
    );
  }
}

class FriendRequestItem {
  final String id;
  final String direction;
  final UserProfile user;
  final DateTime createdAt;

  const FriendRequestItem({
    required this.id,
    required this.direction,
    required this.user,
    required this.createdAt,
  });

  factory FriendRequestItem.fromJson(Map<String, dynamic> json) {
    return FriendRequestItem(
      id: (json['id'] ?? '').toString(),
      direction: (json['direction'] ?? 'incoming').toString(),
      user: UserProfile.fromJson(
        (json['user'] as Map<String, dynamic>?) ?? const {},
      ),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class PostAuthor {
  final String id;
  final String username;
  final String userCode;
  final String fullName;
  final String avatarUrl;
  final String jobTitle;
  final String companyName;
  final String siteLocation;
  final bool isVerified;

  const PostAuthor({
    required this.id,
    required this.username,
    this.userCode = '',
    required this.fullName,
    required this.avatarUrl,
    required this.jobTitle,
    required this.companyName,
    required this.siteLocation,
    required this.isVerified,
  });

  factory PostAuthor.fromJson(Map<String, dynamic> json) {
    return PostAuthor(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      userCode: (json['user_code'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      avatarUrl: (json['avatar_url'] ?? '').toString(),
      jobTitle: (json['job_title'] ?? '').toString(),
      companyName: (json['company_name'] ?? '').toString(),
      siteLocation: (json['site_location'] ?? '').toString(),
      isVerified: json['is_verified'] == true,
    );
  }
}

class PostItem {
  final String id;
  final PostAuthor author;
  final String category;
  final String visibility;
  final String content;
  final List<String> mediaUrls;
  final String locationTag;
  final int likesCount;
  final int commentsCount;
  final bool isLiked;
  final bool isBookmarked;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isEdited => updatedAt.difference(createdAt).inSeconds >= 2;

  PostItem copyWith({
    String? category,
    String? visibility,
    String? content,
    List<String>? mediaUrls,
    String? locationTag,
    int? likesCount,
    int? commentsCount,
    bool? isLiked,
    bool? isBookmarked,
    DateTime? updatedAt,
  }) {
    return PostItem(
      id: id,
      author: author,
      category: category ?? this.category,
      visibility: visibility ?? this.visibility,
      content: content ?? this.content,
      mediaUrls: mediaUrls ?? this.mediaUrls,
      locationTag: locationTag ?? this.locationTag,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      isLiked: isLiked ?? this.isLiked,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  const PostItem({
    required this.id,
    required this.author,
    required this.category,
    required this.visibility,
    required this.content,
    required this.mediaUrls,
    required this.locationTag,
    required this.likesCount,
    required this.commentsCount,
    required this.isLiked,
    required this.isBookmarked,
    required this.createdAt,
    required this.updatedAt,
  });

  factory PostItem.fromJson(Map<String, dynamic> json) {
    final createdAt =
        DateTime.tryParse((json['created_at'] ?? '').toString()) ??
            DateTime.now();
    return PostItem(
      id: (json['id'] ?? '').toString(),
      author: PostAuthor.fromJson(
        (json['author'] as Map<String, dynamic>?) ?? const {},
      ),
      category: (json['category'] ?? 'general').toString(),
      visibility: (json['visibility'] ?? 'friends').toString(),
      content: (json['content'] ?? '').toString(),
      mediaUrls: (json['media_urls'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      locationTag: (json['location_tag'] ?? '').toString(),
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      isLiked: json['is_liked'] == true,
      isBookmarked: json['is_bookmarked'] == true,
      createdAt: createdAt,
      updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()) ??
          createdAt,
    );
  }
}

class CommentItem {
  final String id;
  final PostAuthor author;
  final String content;
  final DateTime createdAt;

  const CommentItem({
    required this.id,
    required this.author,
    required this.content,
    required this.createdAt,
  });

  factory CommentItem.fromJson(Map<String, dynamic> json) {
    return CommentItem(
      id: (json['id'] ?? '').toString(),
      author: PostAuthor.fromJson(
        (json['author'] as Map<String, dynamic>?) ?? const {},
      ),
      content: (json['content'] ?? '').toString(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class ChatMessageItem {
  final String id;
  final String senderId;
  final String recipientId;
  final String body;
  final String mediaUrl;
  final String mediaType; // '', 'image', 'audio'
  final int mediaDurationMs;
  final DateTime? mediaExpiredAt;
  final DateTime? readAt;
  final DateTime createdAt;

  const ChatMessageItem({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.body,
    required this.mediaUrl,
    this.mediaType = '',
    this.mediaDurationMs = 0,
    this.mediaExpiredAt,
    this.readAt,
    required this.createdAt,
  });

  bool get isAudio =>
      mediaType == 'audio' ||
      (mediaType.isEmpty &&
          (mediaUrl.toLowerCase().endsWith('.m4a') ||
              mediaUrl.toLowerCase().endsWith('.aac') ||
              mediaUrl.toLowerCase().endsWith('.ogg') ||
              mediaUrl.toLowerCase().endsWith('.opus')));

  bool get isImage =>
      mediaType == 'image' ||
      (mediaType.isEmpty && mediaUrl.isNotEmpty && !isAudio);

  bool get isMediaExpired => mediaExpiredAt != null;

  String get formattedDuration {
    final totalSecs = (mediaDurationMs / 1000).round().clamp(0, 3600);
    final mm = totalSecs ~/ 60;
    final ss = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  String get previewText {
    if (body.isNotEmpty) return body;
    if (isAudio) {
      if (mediaDurationMs > 0) return '🎤 Pesan suara ($formattedDuration)';
      return '🎤 Pesan suara';
    }
    return '📷 Foto';
  }

  ChatMessageItem copyWith({DateTime? readAt}) {
    return ChatMessageItem(
      id: id,
      senderId: senderId,
      recipientId: recipientId,
      body: body,
      mediaUrl: mediaUrl,
      mediaType: mediaType,
      mediaDurationMs: mediaDurationMs,
      mediaExpiredAt: mediaExpiredAt,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
    );
  }

  factory ChatMessageItem.fromJson(Map<String, dynamic> json) {
    return ChatMessageItem(
      id: (json['id'] ?? '').toString(),
      senderId: (json['sender_id'] ?? '').toString(),
      recipientId: (json['recipient_id'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      mediaUrl: (json['media_url'] ?? '').toString(),
      mediaType: (json['media_type'] ?? '').toString(),
      mediaDurationMs: (json['media_duration_ms'] as num?)?.toInt() ?? 0,
      mediaExpiredAt: json['media_expired_at'] != null
          ? DateTime.tryParse(json['media_expired_at'].toString())
          : null,
      readAt: json['read_at'] != null
          ? DateTime.tryParse(json['read_at'].toString())
          : null,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class ChatThreadItem {
  final UserProfile friend;
  final ChatMessageItem? lastMessage;
  final int unreadCount;

  const ChatThreadItem({
    required this.friend,
    this.lastMessage,
    this.unreadCount = 0,
  });

  factory ChatThreadItem.fromJson(Map<String, dynamic> json) {
    return ChatThreadItem(
      friend: UserProfile.fromJson(
        (json['friend'] as Map<String, dynamic>?) ?? const {},
      ),
      lastMessage: json['last_message'] != null
          ? ChatMessageItem.fromJson(
              json['last_message'] as Map<String, dynamic>,
            )
          : null,
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
    );
  }
}
