import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:settle_app/core/widgets/state_views.dart';

void main() {
  testWidgets('Shared loading view renders spinner and message', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AppLoadingView(message: 'Loading…'))));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Loading…'), findsOneWidget);
  });

  testWidgets('Shared empty view renders title/message and action', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppEmptyView(
      title: 'Nothing here', message: 'No results', actionLabel: 'Retry', onAction: () => tapped = true,
    ))));
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('No results'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(tapped, isTrue);
  });

  testWidgets('Shared error view renders retry callback', (tester) async {
    var retried = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AppErrorView(
      message: "Couldn't load. Check your connection.", onRetry: () => retried = true,
    ))));
    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text("Couldn't load. Check your connection."), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retried, isTrue);
  });

  testWidgets('Offline banner renders saved content message', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AppOfflineBanner())));
    expect(find.textContaining("You're offline"), findsOneWidget);
  });
}
