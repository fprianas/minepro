class UserProfile {
  final String id;
  final String username;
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
  final int postsCount;
  final bool isFollowing;

  const UserProfile({
    required this.id,
    required this.username,
    required this.email,
    required this.fullName,
    required this.bio,
    required this.avatarUrl,
    required this.jobTitle,
    required this.companyName,
    required this.siteLocation,
    required this.certifications,
    required this.accountTier,
    required this.isVerified,
    this.followersCount = 0,
    this.followingCount = 0,
    this.postsCount = 0,
    this.isFollowing = false,
  });

  UserProfile copyWith({
    String? fullName,
    String? bio,
    String? avatarUrl,
    String? jobTitle,
    String? companyName,
    String? siteLocation,
    List<String>? certifications,
    int? followersCount,
    int? followingCount,
    int? postsCount,
    bool? isFollowing,
  }) {
    return UserProfile(
      id: id,
      username: username,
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
      postsCount: postsCount ?? this.postsCount,
      isFollowing: isFollowing ?? this.isFollowing,
    );
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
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
      postsCount: (json['posts_count'] as num?)?.toInt() ?? 0,
      isFollowing: json['is_following'] == true,
    );
  }
}

class PostAuthor {
  final String id;
  final String username;
  final String fullName;
  final String avatarUrl;
  final String jobTitle;
  final String companyName;
  final String siteLocation;
  final bool isVerified;

  const PostAuthor({
    required this.id,
    required this.username,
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
  final String content;
  final List<String> mediaUrls;
  final String locationTag;
  final int likesCount;
  final int commentsCount;
  final bool isLiked;
  final bool isBookmarked;
  final DateTime createdAt;

  const PostItem({
    required this.id,
    required this.author,
    required this.category,
    required this.content,
    required this.mediaUrls,
    required this.locationTag,
    required this.likesCount,
    required this.commentsCount,
    required this.isLiked,
    required this.isBookmarked,
    required this.createdAt,
  });

  PostItem copyWith({
    int? likesCount,
    int? commentsCount,
    bool? isLiked,
    bool? isBookmarked,
  }) {
    return PostItem(
      id: id,
      author: author,
      category: category,
      content: content,
      mediaUrls: mediaUrls,
      locationTag: locationTag,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      isLiked: isLiked ?? this.isLiked,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      createdAt: createdAt,
    );
  }

  factory PostItem.fromJson(Map<String, dynamic> json) {
    return PostItem(
      id: (json['id'] ?? '').toString(),
      author: PostAuthor.fromJson(
        (json['author'] as Map<String, dynamic>?) ?? const {},
      ),
      category: (json['category'] ?? 'general').toString(),
      content: (json['content'] ?? '').toString(),
      mediaUrls: (json['media_urls'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      locationTag: (json['location_tag'] ?? '').toString(),
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      isLiked: json['is_liked'] == true,
      isBookmarked: json['is_bookmarked'] == true,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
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
