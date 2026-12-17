# Production: dependencies must already be installed; listen only on loopback.
api <- plumber::plumb("api.R")
api$run(host = "127.0.0.1", port = 8000)
