package com.kakehashi

import com.jayway.jsonpath.JsonPath
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.get
import kotlin.test.assertContains
import kotlin.test.assertTrue

@SpringBootTest
@AutoConfigureMockMvc
class ActuatorLinksTests(
    @Autowired private val mockMvc: MockMvc,
) {
    @Test
    fun onlyHealthIsExposed() {
        val body =
            mockMvc
                .get("/actuator")
                .andExpect { status { isOk() } }
                .andReturn()
                .response
                .contentAsString
        val names = JsonPath.read<Map<String, Any>>(body, "$._links").keys

        // health には、個別の項目を見る URL の health-path も含まれる
        val unexpected = names.filterNot { it == "self" || it == "health" || it.startsWith("health-") }
        assertTrue(unexpected.isEmpty(), "health 以外の Actuator の URL が公開されています: $unexpected")
        assertContains(names, "health", "/actuator の _links に health がありません")
    }
}
