package com.kakehashi

import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.get

@SpringBootTest
@AutoConfigureMockMvc
class ActuatorExposureTests(
    @Autowired private val mockMvc: MockMvc,
) {
    @ParameterizedTest
    @ValueSource(
        strings = [
            "/actuator/env",
            "/actuator/beans",
            "/actuator/configprops",
            "/actuator/heapdump",
        ],
    )
    fun internalEndpointIsNotFound(path: String) {
        mockMvc.get(path).andExpect {
            status { isNotFound() }
        }
    }
}
