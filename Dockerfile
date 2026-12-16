# Build stage
FROM maven:3.9.11-eclipse-temurin-21 AS build

WORKDIR /usr/src/app
COPY . .
RUN mvn -DskipTests clean package \
 && mkdir -p /usr/src/app/extracted \
 && cd /usr/src/app/extracted \
 && jar -xf /usr/src/app/target/Bento-0.0.1.war

# Copy only the JRE, not the tools and libraries used to fetch and verify it.
FROM eclipse-temurin:21.0.13.1_2-jre-noble AS jre

FROM ubuntu:24.04 AS final

ENV JAVA_HOME=/opt/java/openjdk
ENV PATH="${JAVA_HOME}/bin:${PATH}" LANG=en_US.UTF-8 LANGUAGE=en_US:en LC_ALL=en_US.UTF-8

RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y --with-new-pkgs \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates fontconfig locales tzdata \
 && locale-gen en_US.UTF-8 \
 && rm -rf /var/lib/apt/lists/*

COPY --from=jre /opt/java/openjdk /opt/java/openjdk

WORKDIR /app

RUN install -d -o 65532 -g 65532 /app/logs
USER 65532:65532

EXPOSE 8080

# Copy the exploded WAR (classes + lib jars) rather than running the packaged
# WAR directly. Spring Boot's executable WAR uses a nested-jar classloader
# (WarLauncher) under `java -jar`, which cannot resolve classpath resources
# (e.g. the GraphQL schema files) back to real filesystem paths. Running from
# an exploded directory with a plain classpath keeps those resources as
# regular files without requiring any application code changes.
COPY --from=build /usr/src/app/extracted/WEB-INF/classes /app/classes
COPY --from=build /usr/src/app/extracted/WEB-INF/lib /app/lib

ENTRYPOINT ["java", "-XX:+ExitOnOutOfMemoryError", "-Xms3g", "-Xmx6g", "-cp", "/app/classes:/app/lib/*", "gov.nih.nci.bento.BentoApplication"]
