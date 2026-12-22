package com.kakehashi

import org.junit.jupiter.api.Test
import org.testcontainers.postgresql.PostgreSQLContainer
import java.sql.DriverManager
import kotlin.test.assertEquals

class PostgresConnectionTests {
    @Test
    fun `Testcontainers で起動した PostgreSQL に JDBC で接続して SELECT 1 の結果を得られる`() {
        PostgreSQLContainer("postgres:17-alpine").use { postgres ->
            postgres.start()

            DriverManager.getConnection(postgres.jdbcUrl, postgres.username, postgres.password).use { connection ->
                connection.createStatement().use { statement ->
                    statement.executeQuery("SELECT 1").use { resultSet ->
                        resultSet.next()
                        assertEquals(1, resultSet.getInt(1))
                    }
                }
            }
        }
    }
}
