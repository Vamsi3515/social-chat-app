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

  Future<Post> addPost({required String content, List<String> imageUrls = const []}) async {
    final previous = state;
    try {
      final post = await ApiService.createPost(content, imageUrls);
      state = state.whenData((posts) => [post, ...posts]);
      return post;
    } catch (e) {
      state = previous;
      rethrow;
    }
  }
  
  void clearPosts() {
    state = const AsyncValue.data([]);
  }
}

final postProvider = StateNotifierProvider<PostNotifier, AsyncValue<List<Post>>>((ref) => PostNotifier());
