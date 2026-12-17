# Development entry point. In production Nginx serves the precomputed assets.
api <- plumber::plumb("api.R")
api <- plumber::pr_static(api, "/assets", "data")
api$run(host = "127.0.0.1", port = 8000)
