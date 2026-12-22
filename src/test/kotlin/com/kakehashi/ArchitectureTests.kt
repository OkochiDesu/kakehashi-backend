package com.kakehashi

import com.tngtech.archunit.core.importer.ImportOption
import com.tngtech.archunit.junit.AnalyzeClasses
import com.tngtech.archunit.junit.ArchTest
import com.tngtech.archunit.lang.ArchRule
import com.tngtech.archunit.library.GeneralCodingRules
import com.tngtech.archunit.library.dependencies.SlicesRuleDefinition.slices

// 層（controller、service など）を決めずに使える、一般的な構造の規則。
// 規則の足し方と、違反したときの直し方は docs/notes/kotlin-quality-checks.md
@AnalyzeClasses(packages = ["com.kakehashi"], importOptions = [ImportOption.DoNotIncludeTests::class])
class ArchitectureTests {
    /** com.kakehashi の下のパッケージどうし（入れ子も含め、1つずつ）が、循環して依存しない */
    @ArchTest
    val packagesHaveNoCycles: ArchRule =
        slices()
            .matching("com.kakehashi.(**)")
            .should()
            .beFreeOfCycles()
            // com.kakehashi の下にパッケージがまだないので、対象が空でも成功にする
            .allowEmptyShould(true)

    /** フィールドへの注入（フィールドの @Autowired など）を使わない。コンストラクタで受け取る */
    @ArchTest
    val noFieldInjection: ArchRule =
        // 調べるのはフィールドで、今のコードにはフィールドがないので、対象が空でも成功にする
        GeneralCodingRules.NO_CLASSES_SHOULD_USE_FIELD_INJECTION.allowEmptyShould(true)

    /** System.out、System.err、println を使わない（println は inline 関数で、呼び出し側のクラスに System.out の参照が入るので、この規則で見つかる） */
    @ArchTest
    val noStandardStreams: ArchRule =
        // 調べるのはクラスで、今もあるので、allowEmptyShould は付けない。パッケージの名前を間違えると、対象が空になって失敗する
        GeneralCodingRules.NO_CLASSES_SHOULD_ACCESS_STANDARD_STREAMS
}
