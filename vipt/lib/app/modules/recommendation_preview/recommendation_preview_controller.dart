import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vipt/app/core/utilities/utils.dart';
import 'package:vipt/app/data/models/workout.dart';
import 'package:vipt/app/data/models/meal.dart';
import 'package:vipt/app/data/services/api_service.dart';
import 'package:vipt/app/data/services/data_service.dart';
import 'package:vipt/app/routes/pages.dart';
import 'package:vipt/app/modules/home/home_controller.dart';
import 'package:vipt/app/data/providers/workout_plan_provider.dart';
import 'package:vipt/app/data/models/workout_plan.dart';
import 'dart:math' as math;

// Tắt log để tăng tốc độ - chỉ bật khi cần debug
const bool _enableLogging = false;
void _log(String message) {
  if (_enableLogging && kDebugMode) {
    print(message);
  }
}

class RecommendationPreviewController extends GetxController {
  final apiService = ApiService.instance;

  RxBool isLoading = true.obs;
  RxBool isCreatingPlan = false.obs;
  RxBool isExtending = false.obs;
  RxMap<String, dynamic> recommendationData = <String, dynamic>{}.obs;
  RxList<Workout> recommendedExercises = <Workout>[].obs;
  RxList<Meal> recommendedMeals = <Meal>[].obs;

  String? errorMessage;

  @override
  void onInit() {
    super.onInit();
    loadRecommendation();
  }

  Future<void> loadRecommendation() async {
    try {
      isLoading.value = true;
      errorMessage = null;

      _log('📥 Loading recommendation preview...');
      final data = await apiService.getPlanPreview();
      _log('📦 Recommendation data received: ${data.keys.toList()}');

      recommendationData.assignAll(data);

      // If a workout plan already exists locally for the user, show createdPlanDays
      try {
        final userId = DataService.currentUser?.id ?? '';
        if (userId.isNotEmpty) {
          final planProvider = WorkoutPlanProvider();
          final WorkoutPlan? existingPlan = await planProvider.fetchByUserID(userId);
          if (existingPlan != null) {
            final days = existingPlan.endDate.difference(existingPlan.startDate).inDays + 1;
            recommendationData['createdPlanDays'] = days;
            recommendationData['createdPlanID'] = existingPlan.id;
          }
        }
      } catch (e) {
        _log('⚠️ Error checking existing local plan: $e');
      }

      // Load exercises
      if (data['exercises'] != null && (data['exercises'] as List).isNotEmpty) {
        final exercisesList = (data['exercises'] as List).map((e) {
          final map =
              e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e);
          return Workout.fromMap(map['_id'] ?? map['id'] ?? '', map);
        }).toList();
        recommendedExercises.assignAll(exercisesList);
        _log('✅ Loaded ${exercisesList.length} exercises');
      }

      // Load meals
      if (data['meals'] != null && (data['meals'] as List).isNotEmpty) {
        final mealsList = (data['meals'] as List).map((e) {
          final map =
              e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e);
          return Meal.fromMap(map['_id'] ?? map['id'] ?? '', map);
        }).toList();
        recommendedMeals.assignAll(mealsList);
        _log('✅ Loaded ${mealsList.length} meals');
      }

      isLoading.value = false;
    } catch (e) {
      errorMessage = 'Không thể tải đề xuất: ${e.toString()}';
      isLoading.value = false;
      _log('❌ Lỗi khi load recommendation: $e');
    }
  }

  Future<void> regenerateRecommendation() async {
    await loadRecommendation();
  }

  Future<void> confirmAndCreatePlan() async {
    try {
      isCreatingPlan.value = true;
      UIUtils.showLoadingDialog();

      final data = Map<String, dynamic>.from(recommendationData);

      // Create plan for next 7 days only
      final created = await apiService.createPlanFromRecommendation(
        planLengthInDays: 7,
        dailyGoalCalories: data['dailyGoalCalories'] as num,
        dailyIntakeCalories: data['dailyIntakeCalories'] as num,
        dailyOuttakeCalories: data['dailyOuttakeCalories'] as num,
        recommendedExerciseIDs: (data['recommendedExerciseIDs'] as List)
            .map((e) => e.toString())
            .toList(),
        recommendedMealIDs: (data['recommendedMealIDs'] as List)
            .map((e) => e.toString())
            .toList(),
        startDate: data['startDate'] != null
            ? DateTime.parse(data['startDate'])
            : DateTime.now(),
        endDate:
            data['endDate'] != null ? DateTime.parse(data['endDate']) : null,
      );

      // Save created planID for later extend operations (if present)
      try {
        // prefer top-level planID from server response, fallback to nested plan object
        final planIdTop = created['planID'];
        if (planIdTop != null) {
          recommendationData['createdPlanID'] = planIdTop;
        } else {
          final plan = created['plan'];
          if (plan != null && plan['planID'] != null) {
            recommendationData['createdPlanID'] = plan['planID'];
          }
        }
        // createdDays
        final cDays = created['createdDays'] ?? created['createdDays'];
        recommendationData['createdPlanDays'] = cDays ?? 7;
      } catch (_) {}

      // Start listening to real-time streams (data will be updated automatically)
      DataService.instance.startListeningToStreams();
      DataService.instance.startListeningToUserCollections();

      UIUtils.hideLoadingDialog();
      isCreatingPlan.value = false;

      // Navigate to home
      Get.offAllNamed(Routes.home);
    } catch (e) {
      UIUtils.hideLoadingDialog();
      isCreatingPlan.value = false;

      Get.snackbar(
        'Lỗi',
        'Không thể tạo lộ trình: ${e.toString()}',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );

      _log('❌ Lỗi khi tạo plan: $e');
    }
  }

  /// Quick create plan: delete existing and create new plan immediately
  /// If [forceDays] provided, use it as planLengthInDays; otherwise use recommendationData
  Future<void> quickCreateAndReplacePlan({int? forceDays}) async {
    try {
      isCreatingPlan.value = true;

      UIUtils.showLoadingDialog();

      final data = Map<String, dynamic>.from(recommendationData);

      // Force plan to 7 days by default unless caller explicitly provides forceDays
      final planLength = forceDays ?? 7;

      final created = await apiService.createPlanFromRecommendation(
        planLengthInDays: planLength,
        dailyGoalCalories: data['dailyGoalCalories'] as num,
        dailyIntakeCalories: data['dailyIntakeCalories'] as num,
        dailyOuttakeCalories: data['dailyOuttakeCalories'] as num,
        recommendedExerciseIDs: (data['recommendedExerciseIDs'] as List)
            .map((e) => e.toString())
            .toList(),
        recommendedMealIDs: (data['recommendedMealIDs'] as List)
            .map((e) => e.toString())
            .toList(),
        startDate: data['startDate'] != null
            ? DateTime.parse(data['startDate'])
            : DateTime.now(),
        endDate:
            data['endDate'] != null ? DateTime.parse(data['endDate']) : null,
      );

      // Save created planID for later extend operations (if present)
      try {
        final plan = created['plan'];
        if (plan != null && plan['planID'] != null) {
          recommendationData['createdPlanID'] = plan['planID'];
          // record how many days were actually created (we create 7 by default)
          recommendationData['createdPlanDays'] = planLength;
        }
      } catch (_) {}

      // Start listening to real-time streams (data will be updated automatically)
      DataService.instance.startListeningToStreams();
      DataService.instance.startListeningToUserCollections();

      UIUtils.hideLoadingDialog();
      isCreatingPlan.value = false;

      // Navigate home and show snackbar. After navigation, ensure plan tab selected
      await Get.offAllNamed(Routes.home);
      try {
        final home = Get.find<HomeController>();
        home.tabController.index = HomeController.workoutPlanTabIndex;
      } catch (_) {}
      Get.snackbar('Thành công', 'Đã tạo lại lộ trình', snackPosition: SnackPosition.BOTTOM);
    } catch (e) {
      UIUtils.hideLoadingDialog();
      isCreatingPlan.value = false;
      Get.snackbar(
        'Lỗi',
        'Không thể tạo lộ trình: ${e.toString()}',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
      _log('❌ Lỗi quick create plan: $e');
    }
  }

  /// Extend current created plan by 7 days
  Future<void> extendCreatedPlanBy7() async {
    final createdPlanID = recommendationData['createdPlanID'];
    final data = Map<String, dynamic>.from(recommendationData);
    int? planIdToUse;
    if (createdPlanID != null) {
      planIdToUse = createdPlanID as int;
    } else {
      // Try to fetch latest plan from server
      try {
        final serverPlan = await apiService.getMyPlan();
      if (serverPlan['planID'] != null) {
          planIdToUse = serverPlan['planID'] as int;
          // save for future
          recommendationData['createdPlanID'] = planIdToUse;
          // also compute createdPlanDays from server plan dates if present
          try {
            final sd = DateTime.parse(serverPlan['startDate']);
            final ed = DateTime.parse(serverPlan['endDate']);
            recommendationData['createdPlanDays'] = ed.difference(sd).inDays + 1;
          } catch (_) {}
        }
      } catch (e) {
        _log('⚠️ getMyPlan failed: $e');
      }
    }

    if (planIdToUse == null) {
      Get.snackbar('Lỗi', 'Không tìm thấy plan để mở rộng', snackPosition: SnackPosition.BOTTOM);
      return;
    }

    try {
      isExtending.value = true;
      UIUtils.showLoadingDialog();
      final data = Map<String, dynamic>.from(recommendationData);
      await apiService.extendPlan(
        planID: planIdToUse,
        daysToAdd: 7,
        recommendedExerciseIDs: (data['recommendedExerciseIDs'] as List).map((e) => e.toString()).toList(),
        recommendedMealIDs: (data['recommendedMealIDs'] as List).map((e) => e.toString()).toList(),
      );
      UIUtils.hideLoadingDialog();
      isExtending.value = false;
      Get.snackbar('Thành công', 'Đã thêm 7 ngày', snackPosition: SnackPosition.BOTTOM);
    } catch (e) {
      UIUtils.hideLoadingDialog();
      final err = e.toString().toLowerCase();
      // If server reports plan not found, fallback to create a new 7-day plan
      if (err.contains('plan not found') || err.contains('404')) {
        Get.snackbar('Thông báo', 'Plan không tồn tại trên server, sẽ tạo lại 7 ngày mới', snackPosition: SnackPosition.BOTTOM);
        try {
          await quickCreateAndReplacePlan();
        } catch (createErr) {
          Get.snackbar('Lỗi', 'Không thể tạo lộ trình thay thế: ${createErr.toString()}', snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.red, colorText: Colors.white);
        }
      } else if (err.contains('being extended') || err.contains('is being extended')) {
        // If plan is being extended by another request, retry a few times with backoff
        const int maxRetries = 3;
        int attempt = 0;
        bool succeeded = false;
        while (attempt < maxRetries && !succeeded) {
          final waitMs = (1000 * math.pow(2, attempt)).toInt();
          await Future.delayed(Duration(milliseconds: waitMs));
          try {
            await apiService.extendPlan(
              planID: planIdToUse,
              daysToAdd: 7,
              recommendedExerciseIDs: (data['recommendedExerciseIDs'] as List).map((e) => e.toString()).toList(),
              recommendedMealIDs: (data['recommendedMealIDs'] as List).map((e) => e.toString()).toList(),
            );
            succeeded = true;
            Get.snackbar('Thành công', 'Đã thêm 7 ngày', snackPosition: SnackPosition.BOTTOM);
          } catch (_) {
            attempt++;
          }
        }
        if (!succeeded) {
          Get.snackbar('Lỗi', 'Plan đang được mở rộng bởi request khác. Vui lòng thử lại sau.', snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.red, colorText: Colors.white);
        }
      } else {
        Get.snackbar('Lỗi', 'Không thể mở rộng lộ trình: ${e.toString()}', snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.red, colorText: Colors.white);
      }
      isExtending.value = false;
    }
  }

  String formatDate(String? dateString) {
    if (dateString == null) return 'N/A';
    try {
      final date = DateTime.parse(dateString);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return dateString;
    }
  }

  int get planLengthInDays => recommendationData['planLengthInDays'] ?? 0;
  int get bmr => (recommendationData['bmr'] ?? 0).toInt();
  int get tdee => (recommendationData['tdee'] ?? 0).toInt();
  int get dailyIntakeCalories =>
      (recommendationData['dailyIntakeCalories'] ?? 0).toInt();
  int get dailyOuttakeCalories =>
      (recommendationData['dailyOuttakeCalories'] ?? 0).toInt();
  int get dailyGoalCalories =>
      (recommendationData['dailyGoalCalories'] ?? 0).toInt();
  String get startDate => formatDate(recommendationData['startDate']);
  String get endDate => formatDate(recommendationData['endDate']);
}
