import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import '../models/post.dart';
import 'api_service.dart';

class PostNotifier extends StateNotifier<AsyncValue<List<Post>>> {
  PostNotifier() : super(const AsyncValue.data([]));

  Future<void> loadPosts() async {
    state = const AsyncValue.loading();
    try {
      final posts = await ApiService.getPosts();
      state = AsyncValue.data(posts);
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
    }
  }

  Future<Post> addPost({
    required String content,
    List<String> imageUrls = const [],
    List<int> taggedUserIds = const [],
    String? actorName,
    String visibility = 'PUBLIC',  // NEW: privacy setting
  }) async {
    final previous = state;
    try {
      final post = await ApiService.createPost(content, imageUrls, visibility: visibility);
      // Send mention notifications for all tagged users in one call
      if (taggedUserIds.isNotEmpty) {
        await ApiService.sendMentionNotification(
          mentionedUserIds: taggedUserIds,
          postId: post.id,
          postContent: content,
        );
      }
      state = state.whenData((posts) => [post, ...posts]);
      return post;
    } catch (e) {
      state = previous;
      rethrow;
    }
  }
  
  Future<void> removePost(int postId) async {
    final previous = state;
    try {
      await ApiService.deletePost(postId);
      state = state.whenData((posts) => posts.where((p) => p.id != postId).toList());
    } catch (e) {
      state = previous;
      rethrow;
    }
  }

  Future<Post> editPost(int postId, {required String content, List<String> imageUrls = const []}) async {
    final previous = state;
    try {
      final updated = await ApiService.updatePost(postId, content, imageUrls);
      state = state.whenData((posts) => posts.map((p) => p.id == postId ? updated : p).toList());
      return updated;
    } catch (e) {
      state = previous;
      rethrow;
    }
  }
  
  void clearPosts() {
    state = const AsyncValue.data([]);
  }

  Future<void> refreshPosts() async {
    state = const AsyncValue.loading();
    try {
      final posts = await ApiService.getPosts();
      state = AsyncValue.data(posts);
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
    }
  }
}

final postProvider = StateNotifierProvider<PostNotifier, AsyncValue<List<Post>>>((ref) => PostNotifier());
