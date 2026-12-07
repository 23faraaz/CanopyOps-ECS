# Public RDS certificate bundle

Source: https://truststore.pki.rds.amazonaws.com/eu-west-2/eu-west-2-bundle.pem

Downloaded over HTTPS on 7 December 2026. SHA-256: 17c557502061c4879b844fff983288a2fb07d520f4cf2a5de60f5cda800a4494

This file contains public CA certificates, not credentials or a private key. ECS tasks must set PGSSLMODE=verify-full and PGSSLROOTCERT=/app/canopy/certs/eu-west-2-bundle.pem. Local Compose settings are unchanged. Refresh and review this bundle when AWS rotates its authorities.
