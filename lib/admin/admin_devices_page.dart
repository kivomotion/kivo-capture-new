import 'package:flutter/material.dart';
import 'package:kivomotion/global_data.dart';
import 'package:kivomotion/widgets/custom_nav_bar.dart';
import 'package:flutter/foundation.dart';

class AdminDevicesPage extends StatefulWidget {
  const AdminDevicesPage({Key? key}) : super(key: key);

  @override
  State<AdminDevicesPage> createState() => _AdminDevicesPageState();
}

class _AdminDevicesPageState extends State<AdminDevicesPage> {
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            kIsWeb ? _buildWebView(context) : _buildMobileView(context),
          ],
        ),
      ),
    );
  }

  Widget _buildWebView(BuildContext context) {
    return Center(child: Text('Devices', style: TextStyle(fontSize: 24)));
  }

  Widget _buildMobileView(BuildContext context) {
    return wirePanel(
      height: MediaQuery.of(context).size.height,
      
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.transparent, width: 0),
      padding: EdgeInsets.only(
          top: MediaQuery.of(context).size.height * 0.05, left: 12, right: 12),
      child: Stack(
        children: [
          Column(
            children: [
              Text(
                  'Devices',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
             SmallCenteredPanel(
                height: MediaQuery.of(context).size.height * 0.9,
                borderRadius: BorderRadius.circular(12),
                margin: const EdgeInsets.all(0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Search UUID, Serial Number, or Name',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) {
                          setState(() {
                          });
                        },
                      ),
                    ),
                    if (true)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          headingRowColor: MaterialStateProperty.all<Color>(AppColors.card),
                          dataRowHeight: MediaQuery.of(context).size.height * 0.07,
                          dividerThickness: 0.2,
                          showCheckboxColumn: false, // Hide the selection checkbox
                          columns: const [
                            DataColumn(label: Text('Name')),
                            DataColumn(label: Text('Serial Number')),
                            DataColumn(label: Text('UUID')),
                            DataColumn(label: Text('Status')),
                            DataColumn(label: Text('Hardware')),
                            DataColumn(label: Text('Firmware')),
                            DataColumn(label: Text('Error / Maintenance')),
                            DataColumn(label: Text('Last Cloud Sync')),
                            DataColumn(label: Text('Action')),
                          ],
                          rows: [],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 0,
            child: AdminCustomNavBar(selectedIndex: 2),
          ),
        ],
      ),
    );
  }

}
