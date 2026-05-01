// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
//
// This file is part of the Kivo Motion project.  
// Unauthorized copying of this file, via any medium is strictly prohibited.  
// Proprietary and confidential.
//
// Written by Emmanuel Despi, 2025.
// Change Log - 
// 2025-15-05 Initial Project Creation

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class FeedbackFormContainer extends StatefulWidget {
  final Function(String, String, String) onSubmit;
  final String? defaultType;
  const FeedbackFormContainer({Key? key, required this.onSubmit, this.defaultType}) : super(key: key);

  @override
  _FeedbackFormContainerState createState() => _FeedbackFormContainerState();
}

class _FeedbackFormContainerState extends State<FeedbackFormContainer> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _bodyController = TextEditingController();
  String _selectedCategory = 'General';
  late String _selectedType;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.defaultType ?? 'Feedback';
  }

  @override
  void didUpdateWidget(covariant FeedbackFormContainer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.defaultType != null && widget.defaultType != _selectedType) {
      setState(() {
        _selectedType = widget.defaultType!;
      });
    }
  }

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  void _handleSubmit() async {
    if (_formKey.currentState!.validate()) {
      setState(() { _isSubmitting = true; });
      await widget.onSubmit(
        _bodyController.text.trim(),
        _selectedCategory,
        _selectedType,
      );
      setState(() { _isSubmitting = false; });
      _bodyController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Feedback submitted!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color.fromARGB(0, 255, 255, 255),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _bodyController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Your feedback',
                  border: OutlineInputBorder(),
                  labelStyle: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16),
                ),
                style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16.sp.clamp(16, 18)),
                validator: (value) => value == null || value.trim().isEmpty ? 'Please enter feedback' : null,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Flexible(
                    fit: FlexFit.loose,
                    child: DropdownButtonFormField<String>(
                      value: _selectedCategory,
                      items: const [
                        DropdownMenuItem(value: 'General', child: Text('General', style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16))),
                        DropdownMenuItem(value: 'UI', child: Text('UI', style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16))),
                        DropdownMenuItem(value: 'Performance', child: Text('Performance', style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16))),
                        DropdownMenuItem(value: 'Other', child: Text('Other', style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16))),
                      ],
                      onChanged: (val) => setState(() => _selectedCategory = val ?? 'General'),
                      decoration: const InputDecoration(labelText: 'Category', labelStyle: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16)),
                      style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16.sp.clamp(16, 18)),
                      dropdownColor: Colors.black,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    fit: FlexFit.loose,
                    child: AbsorbPointer(
                      absorbing: true,
                      child: DropdownButtonFormField<String>(
                        value: _selectedType,
                        items: const [
                          DropdownMenuItem(value: 'Feedback', child: Text('Feedback', style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16))),
                          DropdownMenuItem(value: 'Bug', child: Text('Bug', style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16))),
                          DropdownMenuItem(value: 'Suggestion', child: Text('Suggestion', style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16))),
                        ],
                        onChanged: null,
                        decoration: const InputDecoration(labelText: 'Type', labelStyle: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16)),
                        style: TextStyle(color: Color.fromARGB(221, 255, 255, 255), fontSize: 16.sp.clamp(16, 18)),
                        dropdownColor: Colors.black,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _handleSubmit,
                child: _isSubmitting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black87))
                    : Text('Submit', style: TextStyle(color: Colors.black87, fontSize: 16.sp.clamp(16, 18))),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue[100],
                  foregroundColor: Colors.black87,
                  textStyle: TextStyle(color: Colors.black87, fontSize: 16.sp.clamp(16, 18)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
