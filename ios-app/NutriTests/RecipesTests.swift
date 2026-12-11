import NutriKit
import XCTest
@testable import Nutri

/// "Recipes": the form keeps what is typed and does not save a recipe with a hole in it.
final class RecipesTests: XCTestCase {
    private func food(_ name: String, kcal: Double?) -> Food {
        Food(id: "f-" + name, name: name, source: .user, isMine: true, basis: .g, per100: Nutrients(kcal: kcal))
    }
    private func recipe(_ name: String, items: [Recipe.Item]? = nil) -> Recipe {
        Recipe(id: name, name: name, servings: 2, yieldGrams: 400, per100: Nutrients(kcal: 100), items: items)
    }

    func testWhatIsMissingIsSaidInOrder() {
        var form = RecipeForm()
        XCTAssertEqual(form.missing, .name)
        form.name = "Soup"
        form.servings.text = ""
        XCTAssertEqual(form.missing, .servings)
        form.servings.text = "2"
        XCTAssertEqual(form.missing, .ingredients)
        form.add(food("Rice", kcal: 130), grams: 200)
        XCTAssertNil(form.missing)
        form.yield.text = "x"
        XCTAssertEqual(form.missing, .yield)
        form.yield.text = ""
        form.ingredients[0].grams.text = ""
        XCTAssertEqual(form.missing, .weight(of: "Rice"), "it would disappear from the saved recipe")
    }
    func testCaloriesFollowTheDigits() {
        var form = RecipeForm()
        form.name = "Soup"
        form.servings.text = "2"
        form.add(food("Rice", kcal: 130), grams: 200)
        XCTAssertEqual(form.kcalPerServing.text, "130")
        form.ingredients[0].grams.text = "100"
        XCTAssertEqual(form.kcalPerServing.text, "65")
        form.add(food("Herbs", kcal: nil), grams: 5)
        XCTAssertTrue(form.kcalPerServing.isUnknown, "unknown is not 0")
    }
    func testAnEstimateKeepsItsSign() {
        let item = Recipe.Item(foodID: nil, name: "Sauce", grams: 50, nutrients: Nutrients(kcal: 80))
        let form = RecipeForm(recipe("Soup", items: [item]))
        XCTAssertEqual(form.ingredients.count, 1)
        XCTAssertTrue(form.ingredients[0].isEstimate)
        XCTAssertTrue(form.kcalPerServing.text.hasPrefix("≈"), form.kcalPerServing.text)
    }
    func testTheFormReadsASavedRecipe() {
        let saved = recipe("Soup", items: [Recipe.Item(foodID: "f", name: "Rice", grams: 200, nutrients: Nutrients(kcal: 260))])
        let form = RecipeForm(saved)
        XCTAssertNil(form.missing)
        XCTAssertEqual(form.servings.value, 2)
        XCTAssertEqual(form.draft.yieldGrams, 400, "the finished dish weighs more than its ingredients")
        XCTAssertEqual(form.draft.items.map(\.grams), [200])
    }
    func testFindingARecipe() {
        let recipes = [recipe("Šaltibarščiai su bulvėmis"), recipe("Salmon bowl")]
        XCTAssertEqual(RecipeText.matching("bulvemis salti", in: recipes).map(\.name), ["Šaltibarščiai su bulvėmis"])
        XCTAssertEqual(RecipeText.matching(" ", in: recipes).count, 2)
        XCTAssertTrue(RecipeText.matching("pizza", in: recipes).isEmpty)
    }
}
