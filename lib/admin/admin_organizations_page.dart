import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kivomotion/widgets/custom_nav_bar.dart';

class AdminOrganizationsPage extends StatefulWidget {
  const AdminOrganizationsPage({Key? key}) : super(key: key);

  @override
  State<AdminOrganizationsPage> createState() => _AdminOrganizationsPageState();
}

class _AdminOrganizationsPageState extends State<AdminOrganizationsPage> {
  String? userCount;
  String? userCountPercentage;
  String? orgCount;
  String? orgCountPercentage;

  @override
  void initState() {
    super.initState();
    _getUserCount();
    _getOrgCount();
    // TODO: Add any initialization logic here
  }

  Future<void> _getUserCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final oldUserCountStr = prefs.getString('userCount');
      final int oldUserCount = int.tryParse(oldUserCountStr ?? '0') ?? 0;
      const url =
          'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'getAllUser'}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final int newUserCount =
            data['count'] is int
                ? data['count']
                : int.tryParse(data['count'].toString()) ?? 0;
        double percentChange = 0;
        if (oldUserCount > 0) {
          percentChange = ((newUserCount - oldUserCount) / oldUserCount) * 100;
        }
        setState(() {
          userCount = newUserCount.toString();
          userCountPercentage = percentChange.toStringAsFixed(0);
        });
        // Update shared prefs if changed
        if (newUserCount != oldUserCount) {
          prefs.setString('userCount', newUserCount.toString());
        }
      } else {
        // Handle error response
      }
    } catch (e) {
      // Handle errors
    }
  }

  Future<void> _getOrgCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final oldOrgCountStr = prefs.getString('orgCount');
      final int oldOrgCount = int.tryParse(oldOrgCountStr ?? '0') ?? 0;
      const url =
          'https://gh2tr25qik.execute-api.ap-southeast-2.amazonaws.com/kivoGateway/kivoUserData';
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'getAllOrg'}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final int newOrgCount =
            data['count'] is int
                ? data['count']
                : int.tryParse(data['count'].toString()) ?? 0;
        double percentChange = 0;
        if (oldOrgCount > 0) {
          percentChange = ((newOrgCount - oldOrgCount) / oldOrgCount) * 100;
        }
        setState(() {
          orgCount = newOrgCount.toString();
          orgCountPercentage = percentChange.toStringAsFixed(0);
        });
        // Update shared prefs if changed
        if (newOrgCount != oldOrgCount) {
          prefs.setString('orgCount', newOrgCount.toString());
        }
      } else {
        // Handle error response
      }
    } catch (e) {
      // Handle errors
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            kIsWeb ? _buildWebView(context) : _buildMobileView(context),
          ],
        ),
      ),
    );
  }

  // @override
  // Widget build(BuildContext context) {
  //   return SafeArea(
  //     bottom: false,
  //     child: Scaffold(
  //       body: LayoutBuilder(
  //         builder: (context, constraints) {
  //           final isMobile = constraints.maxWidth < 800 && !kIsWeb;
  //           return Stack(
  //             children: [
  //               SingleChildScrollView(
  //                 child: kIsWeb ? _buildWeb(context) : _buildMobile(context),
  //               ),
  //               if (isMobile)
  //                 Positioned(
  //                   left: 24,
  //                   right: 24,
  //                   bottom: 0,
  //                   child: AdminCustomNavBar(selectedIndex: 0),
  //                 ),
  //               if (!isMobile && kIsWeb)
  //                 Positioned(
  //                   left: 0,
  //                   top: 0,
  //                   bottom: 0,
  //                   child: AdminCustomNavBar(selectedIndex: 0),
  //                 ),
  //             ],
  //           );
  //         },
  //       ),
  //     ),
  //   );
  // }

  Widget _buildWebView(BuildContext context) {
    return wirePanel(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Text(
            'Admin Overview',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 20),
          Text(
            'This is the admin overview page. Here you can see a summary of all your data and activities.',
          ),
        ],
      ),
    );
  }

  Widget _buildMobileView(BuildContext context) {
    return wirePanel(
      height: MediaQuery.of(context).size.height,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.transparent, width: 0),
      padding: EdgeInsets.only(
          top: MediaQuery.of(context).size.height * 0.047, left: 12, right: 12),
      child: Stack(
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Overview',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                ],
              ),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [_userDetailsWidget(), _deviceDetailsWidget()],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [_orgDetailsWidget(), _sessionDetailsWidget()],
              ),
            ],
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 0,
            child: AdminCustomNavBar(selectedIndex: 0),
          ),
        ],
      ),
    );
  }

  Widget _userDetailsWidget() {
    return SmallCenteredPanel(
      width: MediaQuery.of(context).size.width * 0.42,
      margin: EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              wirePanel(
                border: Border.all(color: AppColors.transparent, width: 0),
                color: AppColors.blue.withOpacity(0.2),
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: const Icon(Icons.group, size: 22),
              ),
              wirePanel(
                border: Border.all(color: AppColors.transparent, width: 0),
                color: AppColors.green.withOpacity(0.2),
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: Text(
                  '${userCountPercentage ?? ''}%',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          SizedBox(height: 22),
          Text(
            '${userCount ?? ''}',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text(
            'Total Users',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
          ),
        ],
      ),
    );
  }

  Widget _deviceDetailsWidget() {
    return SmallCenteredPanel(
      margin: EdgeInsets.all(4),
      width: MediaQuery.of(context).size.width * 0.42,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              wirePanel(
                border: Border.all(color: AppColors.transparent, width: 0),
                color: AppColors.red.withOpacity(0.2),
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: const Icon(Icons.smartphone, size: 22),
              ),
              wirePanel(
                border: Border.all(color: AppColors.transparent, width: 0),
                color: AppColors.green.withOpacity(0.2),
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: const Icon(Icons.business, size: 22),
              ),
            ],
          ),
          SizedBox(height: 22),
          Text(
            '3,538',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text(
            'Total Devices',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
          ),
        ],
      ),
    );
  }

  Widget _orgDetailsWidget() {
    return SmallCenteredPanel(
      margin: EdgeInsets.all(4),
      width: MediaQuery.of(context).size.width * 0.42,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              wirePanel(
                border: Border.all(color: AppColors.transparent, width: 0),
                color: AppColors.green.withOpacity(0.2),
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: const Icon(Icons.business, size: 22),
              ),
              wirePanel(
                border: Border.all(color: AppColors.transparent, width: 0),
                color: AppColors.green.withOpacity(0.2),
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: Text(
                  '${orgCountPercentage ?? ''}%',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          SizedBox(height: 22),
          Text(
            '${orgCount ?? ''}',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text(
            'Organizations',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
          ),
        ],
      ),
    );
  }

  Widget _sessionDetailsWidget() {
    return SmallCenteredPanel(
      margin: EdgeInsets.all(4),
      width: MediaQuery.of(context).size.width * 0.42,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              wirePanel(
                border: Border.all(color: AppColors.transparent, width: 0),
                color: AppColors.yellow.withOpacity(0.2),
                padding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                child: const Icon(Icons.upload, size: 22),
              ),
            ],
          ),
          SizedBox(height: 22),
          Text(
            '323',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text(
            'Sessions Today',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
          ),
        ],
      ),
    );
  }
}
