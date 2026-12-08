import 'package:flutter/material.dart';
import '../services/category_api.dart';


class Category {
  const Category({
    required this.id,
    required this.name,
    this.iconUrl,
  });

  final int id;
  final String name;
  final String? iconUrl;

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      iconUrl: json['icon_url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'icon_url': iconUrl,
    };
  }
}
