import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/post.dart';
import 'api_service.dart';

class PostNotifier extends StateNotifier<AsyncValue<List<Post>>> {
  PostNotifier() : super(const AsyncValue.loading()) {
    loadPosts();
  }

  Future<void> loadPosts() async {
    state = const AsyncValue.loading();
    try {
      final posts = await ApiService.getPosts();
      state = AsyncValue.data(posts);
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
    }
  }

  Future<void> addPost(String content, List<String> imageUrls) async {
    try {
      final newPost = await ApiService.createPost(content, imageUrls);
      state = state.whenData((posts) => [newPost, ...posts]);
    } catch (e) {
      // Handle error
    }
  }
}

final postProvider = StateNotifierProvider<PostNotifier, AsyncValue<List<Post>>>((ref) => PostNotifier());
