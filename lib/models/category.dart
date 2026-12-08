import 'package:flutter/material.dart';
import '../services/category_api.dart';


class Category {
  Category({
    required this.name,
    this.iconUrl,
  });

  final String name;
  final String? iconUrl;

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      name: json['name'] as String,
      iconUrl: json['icon_url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'icon_url': iconUrl,
    };
  }
}
