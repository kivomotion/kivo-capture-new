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
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'feedback_form_container.dart';

class FeedbackHomePage extends StatefulWidget {
  const FeedbackHomePage({super.key});

  @override
  State<FeedbackHomePage> createState() => _FeedbackHomePageState();
}

class _FeedbackHomePageState extends State<FeedbackHomePage> {
  int selectedIndex = 0;
  bool _formVisible = true;

  final List<String> containerLabels = [
    'Container 1',
    'Container 2',
    'Container 3',
  ];

  List<Map<String, dynamic>> feedbackList = [];

  List<Map<String, dynamic>> get filteredFeedbackList {
    String selectedType = selectedIndex == 0
        ? 'Feedback'
        : selectedIndex == 1
            ? 'Bug'
            : 'Suggestion';
    return feedbackList.where((item) =>
      (item['fbType']?.toString().toLowerCase() ?? '') == selectedType.toLowerCase()
    ).toList();
  }

  @override
  void initState() {
    super.initState();
    fetchFeedbackList();
  }

  Future<void> fetchFeedbackList() async {
    final url = Uri.parse('https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoFeedback');
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'fetchAll'}),
      );
      if (response.statusCode == 200) {
        final Map<String, dynamic> resp = jsonDecode(response.body);
        final List<dynamic> items = resp['items'] ?? [];
        setState(() {
          feedbackList = items.cast<Map<String, dynamic>>();
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load feedback: ${response.body}')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading feedback: ${e.toString()}')),
      );
    }
  }

  Future<void> upvoteFeedback(String feedbackId) async {
    final url = Uri.parse('https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoFeedback');
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'upvote', 'feedbackId': feedbackId}),
      );
      if (response.statusCode == 200) {
        await fetchFeedbackList();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to upvote: ${response.body}')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  Future<void> submitFeedback({
    required String fbBody,
    required String fbCategory,
    required String fbType,
  }) async {
    final url = Uri.parse('https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoFeedback');
    final Map<String, dynamic> payload = {
      'action': 'create',
      'fbBody': fbBody,
      'fbCategory': fbCategory,
      'fbType': fbType,
    };
    try {
      final response = await http.post( 
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      debugPrint('Submit feedback response: \nStatus: ${response.statusCode}\nBody: ${response.body}');
      if (response.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Feedback submitted!')),
        );
        await fetchFeedbackList();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit feedback: ${response.body}')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: const Color.fromARGB(141, 42, 42, 42),
        appBar: AppBar(
          backgroundColor: const Color.fromARGB(141, 42, 42, 42),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () {
              Navigator.of(context).pop();
            },
            tooltip: 'Back to Home',
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Center(
                  child: Image.asset(
                    'assets/images/kivo-stacked-small.png',
                    width: 110,
                    height: 42,
                    fit: BoxFit.contain,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8.0, bottom: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ElevatedButton(
                        onPressed: () => setState(() => selectedIndex = 0),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: selectedIndex == 0 ? Colors.blue[700] : Colors.blue[300],
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          minimumSize: const Size(80, 40),
                        ),
                        child: const Text('Feedback'),
                      ),
                      const SizedBox(width: 16),
                      ElevatedButton(
                        onPressed: () => setState(() => selectedIndex = 1),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: selectedIndex == 1 ? Colors.blue[700] : Colors.blue[300],
                          foregroundColor: const Color.fromARGB(255, 255, 255, 255),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          minimumSize: const Size(80, 40),
                        ),
                        child: const Text('Bugs'),
                      ),
                      const SizedBox(width: 16),
                      ElevatedButton(
                        onPressed: () => setState(() => selectedIndex = 2),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: selectedIndex == 2 ? Colors.blue[700] : Colors.blue[300],
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          minimumSize: const Size(80, 40),
                        ),
                        child: const Text('Suggestions'),
                      ),
                    ],
                  ),
                ),
                if (selectedIndex == 0 || selectedIndex == 1 || selectedIndex == 2)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8.0),
                    child: Column(
                      children: [

                        StatefulBuilder(
                          builder: (context, setFormState) {
                            return Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    IconButton(
                                      icon: Icon(
                                        _formVisible ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                                        size: 28,
                                        color: Colors.blue[700],
                                      ),
                                      onPressed: () {
                                        setFormState(() {
                                          _formVisible = !_formVisible;
                                        });
                                      },
                                    ),
                                  ],
                                ),
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                  child: _formVisible
                                      ? Container(
                                          width: 340.w.clamp(340, 980),
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: const Color.fromARGB(102, 255, 66, 66),
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(color: Color.fromARGB(255, 141, 140, 140), width: 2),
                                          ),
                                          child: FeedbackFormContainer(
                                            onSubmit: (body, category, type) => submitFeedback(
                                              fbBody: body,
                                              fbCategory: category,
                                              fbType: type,
                                            ),
                                            defaultType: selectedIndex == 0
                                                ? 'Feedback'
                                                : selectedIndex == 1
                                                    ? 'Bug'
                                                    : 'Suggestion',
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 8),

                        Container(
                          width: 340.w.clamp(340, 1080),
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                          decoration: BoxDecoration(
                            color: const Color.fromARGB(52, 231, 231, 231),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Color.fromARGB(255, 141, 140, 140), width: 2),
                          ),
                          child: ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: filteredFeedbackList.length,
                            itemBuilder: (context, index) {
                              final item = filteredFeedbackList[index];
                              return Card(
                                color: const Color.fromARGB(157, 231, 231, 231),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: const BorderSide(color: Color.fromARGB(40, 100, 100, 100), width: 1),
                                ),
                                margin: const EdgeInsets.symmetric(vertical: 6),
                                child: Padding(
                                  padding: const EdgeInsets.all(14.0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          if (item['fbType'] != null)
                                            Container(
                                              margin: const EdgeInsets.only(right: 8),
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: Colors.blue[50],
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                item['fbType'],
                                                style: TextStyle(fontSize: 16.sp.clamp(16, 18), fontWeight: FontWeight.w600, color: Colors.blue),
                                              ),
                                            ),
                                          if (item['fbCategory'] != null)
                                            Container(
                                              margin: const EdgeInsets.only(right: 8),
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: Colors.green[50],
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                item['fbCategory'],
                                                style: TextStyle(fontSize: 16.sp.clamp(16, 18), fontWeight: FontWeight.w600, color: Colors.green),
                                              ),
                                            ),
                                          const Spacer(),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: Colors.blueGrey[100],
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              item['fbStatus']?.toString() ?? 'Open',
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        item['fbBody'] ?? '',
                                        style:  TextStyle(fontSize: 18.sp.clamp(18, 22), fontWeight: FontWeight.w500, color: Colors.black87),
                                      ),
                                      const SizedBox(height: 12),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.end,
                                        children: [
                                          IconButton(
                                            icon: Icon(Icons.arrow_upward, color: Colors.blue[700]),
                                            onPressed: () => upvoteFeedback(item['id']),
                                            tooltip: 'Upvote',
                                          ),
                                          Text(
                                            (item['fbUpvote'] ?? 0).toString(),
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    width: 340.w.clamp(340, 580),
                    height: 80,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(255, 184, 184, 184),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color.fromARGB(255, 120, 120, 120), width: 3),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      containerLabels[selectedIndex],
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
