import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/quantity_failure.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';

String formatQuantityFailureMessage(QuantityFailure failure) {
  return switch (failure) {
    InvalidQuantityFormat _ ||
    NonPositiveQuantity _ => 'Introduce una cantidad mayor que cero.',
    QuantityNotAllowedForToTaste _ =>
      'Los ingredientes «al gusto» no llevan cantidad numérica.',
    IncompatibleUnitAdjustment _ =>
      'Solo puedes cambiar entre unidades compatibles.',
  };
}

String formatRecipeDomainFailureMessage(RecipeFailure failure) {
  return switch (failure) {
    EmptyRecipeTitle _ => 'Introduce un título para la receta.',
    EmptyRecipeMealSlots _ => 'Selecciona al menos una franja de comida.',
    EmptyRecipeIngredients _ => 'Añade al menos un ingrediente.',
    EmptyIngredientName _ => 'Introduce el nombre del ingrediente.',
    InvalidIngredientQuantity(cause: final cause) =>
      formatQuantityFailureMessage(cause),
    RecipeInUseInActiveMenu _ =>
      'Esta receta está en el menú activo. Retírala primero del menú para editarla o borrarla.',
    RecipeNotFound _ => 'La receta ya no está disponible en el catálogo.',
  };
}

String formatRecipeFailureMessage(AppFailure<RecipeFailure> failure) {
  return switch (failure) {
    BusinessFailure<RecipeFailure>(failure: final domainFailure) =>
      formatRecipeDomainFailureMessage(domainFailure),
    InfraFailure<RecipeFailure>(failure: final infraFailure) =>
      formatInfrastructureFailureMessage(infraFailure),
  };
}
