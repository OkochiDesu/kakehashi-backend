package com.kakehashi

import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.runApplication

@SpringBootApplication
class KakehashiApplication

fun main(args: Array<String>) {
    runApplication<KakehashiApplication>(*args)
}
