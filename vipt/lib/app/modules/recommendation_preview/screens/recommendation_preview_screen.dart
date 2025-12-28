import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:vipt/app/core/values/colors.dart';
import 'package:vipt/app/core/values/values.dart';
import 'package:vipt/app/modules/recommendation_preview/recommendation_preview_controller.dart';
import 'package:vipt/app/modules/recommendation_preview/widgets/calorie_info_card.dart';
import 'package:vipt/app/modules/recommendation_preview/widgets/exercise_preview_list.dart';
import 'package:vipt/app/modules/recommendation_preview/widgets/meal_preview_list.dart';
import 'package:vipt/app/modules/recommendation_preview/widgets/plan_info_card.dart';

class RecommendationPreviewScreen extends StatelessWidget {
  const RecommendationPreviewScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Lộ trình đề xuất',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: GetX<RecommendationPreviewController>(
        builder: (controller) {
          if (controller.isLoading.value) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (controller.errorMessage != null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 64,
                    color: AppColor.errorColor,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    controller.errorMessage!,
                    style: Theme.of(context).textTheme.bodyLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => controller.loadRecommendation(),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            padding: AppDecoration.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Text(
                  'Dựa trên thông tin của bạn, chúng tôi đã tạo một lộ trình phù hợp:',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 24),

                // Plan Info Card
                PlanInfoCard(controller: controller),
                const SizedBox(height: 16),

                // Calorie Info Card
                CalorieInfoCard(controller: controller),
                const SizedBox(height: 24),

                // Exercises Preview
                Text(
                  'Bài tập được đề xuất',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                ExercisePreviewList(controller: controller),
                const SizedBox(height: 24),

                // Meals Preview
                Text(
                  'Bữa ăn được đề xuất',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                MealPreviewList(controller: controller),
                const SizedBox(height: 32),

                // Single action button: create 7 days if no plan, otherwise extend by 7 days
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: Obx(() {
                    final hasPlan = controller.recommendationData['createdPlanID'] != null;
                    final isBusy = controller.isCreatingPlan.value || controller.isExtending.value;
                    final label = hasPlan ? 'Tạo thêm 7 ngày' : 'Tạo lộ trình (7 ngày)';
                    final background = hasPlan ? Colors.green : Colors.transparent;
                    final foreground = hasPlan ? Colors.white : Colors.red;

                    return ElevatedButton(
                      onPressed: isBusy
                          ? null
                          : () {
                              if (hasPlan) {
                                controller.extendCreatedPlanBy7();
                              } else {
                                controller.quickCreateAndReplacePlan();
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: background,
                        elevation: hasPlan ? 2 : 0,
                        side: hasPlan ? null : BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 16,
                          color: foreground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }

 
}

