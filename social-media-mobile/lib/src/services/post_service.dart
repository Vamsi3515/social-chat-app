import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/post.dart';

class PostNotifier extends StateNotifier<List<Post>> {
  PostNotifier() : super(List.from(mockPosts));

  void addPost(Post p) {
    state = [p, ...state];
  }
}

final postProvider = StateNotifierProvider<PostNotifier, List<Post>>((ref) => PostNotifier());
