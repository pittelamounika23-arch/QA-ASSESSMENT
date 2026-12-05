# Automation (bonus): Java, JUnit 5, REST Assured

Three API tests: create-and-read-back, update refused without credentials, delete then 404.
Requires Java 17+ and Maven.

    export RB_USER=<api username>   # from the Restful-booker docs
    export RB_PASS=<api password>
    mvn test

Credentials are read from environment variables only; the delete test is skipped if they are missing.
Optional: `RB_BASE` to point at a local instance. Assertions check status, body values and side effects, not just 200.
