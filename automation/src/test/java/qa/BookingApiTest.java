package qa;

import static io.restassured.RestAssured.given;
import static org.hamcrest.Matchers.*;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import io.restassured.RestAssured;
import io.restassured.http.ContentType;
import java.util.Map;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

/** Restful-booker API tests. Credentials come from env vars RB_USER and RB_PASS (never committed). */
class BookingApiTest {

    private static String token;

    private static Map<String, Object> payload() {
        return Map.of(
            "firstname", "Test",
            "lastname", "Qa",
            "totalprice", 150,
            "depositpaid", true,
            "bookingdates", Map.of("checkin", "2026-03-10", "checkout", "2026-03-12"),
            "additionalneeds", "none");
    }

    @BeforeAll
    static void setUp() {
        RestAssured.baseURI = System.getenv().getOrDefault("RB_BASE", "https://restful-booker.herokuapp.com");
        // Print the full request and response whenever an assertion fails
        RestAssured.enableLoggingOfRequestAndResponseIfValidationFails();
        String user = System.getenv("RB_USER");
        String pass = System.getenv("RB_PASS");
        if (user != null && pass != null) {
            token = given().contentType(ContentType.JSON).accept(ContentType.JSON)
                .body(Map.of("username", user, "password", pass))
                .post("/auth")
                .then().statusCode(200).body("token", not(emptyOrNullString()))
                .extract().path("token");
        }
    }

    private static int createBooking() {
        return given().contentType(ContentType.JSON).accept(ContentType.JSON)
            .body(payload())
            .post("/booking")
            .then().statusCode(200)
            .extract().path("bookingid");
    }

    // TC-01 at API layer: what I create is what I read back
    @Test
    void createdBookingCanBeReadBackWithSameValues() {
        int id = createBooking();
        given().accept(ContentType.JSON)
            .get("/booking/{id}", id)
            .then().statusCode(200)
            .body("firstname", equalTo("Test"))
            .body("totalprice", equalTo(150))
            .body("depositpaid", equalTo(true))
            .body("bookingdates.checkin", equalTo("2026-03-10"))
            .body("bookingdates.checkout", equalTo("2026-03-12"))
            .time(lessThan(3000L));
    }

    // Auth rule: changing a booking without credentials must be refused
    @Test
    void updateWithoutCredentialsIsForbidden() {
        given().contentType(ContentType.JSON).accept(ContentType.JSON)
            .body(payload())
            .put("/booking/1")
            .then().statusCode(403);
    }

    // State change: delete then confirm it is really gone
    @Test
    void deletedBookingIsGone() {
        assumeTrue(token != null, "Set RB_USER and RB_PASS to run this test");
        int id = createBooking();
        int status = given().cookie("token", token)
            .delete("/booking/{id}", id)
            .then().extract().statusCode();
        assertTrue(status == 200 || status == 201 || status == 204, "unexpected delete status " + status);
        given().accept(ContentType.JSON).get("/booking/{id}", id).then().statusCode(404);
    }
}
