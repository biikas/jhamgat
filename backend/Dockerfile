# Build:  docker build -t group-expenses-api .        (after: mvn -DskipTests package)
# Run:    docker run -d --name group-expenses --env-file deploy/group-expenses.env \
#           -e APP_UPLOAD_DIR=/data/uploads -v group-expenses-uploads:/data -p 18080:18080 group-expenses-api
FROM eclipse-temurin:17-jre
RUN useradd --system --home /app groupexp && mkdir -p /app /data/uploads && chown -R groupexp /app /data
WORKDIR /app
COPY target/group-expenses.war /app/group-expenses.war
USER groupexp
EXPOSE 18080
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s CMD wget -qO- http://127.0.0.1:18080/api/health || exit 1
ENTRYPOINT ["sh", "-c", "exec java $JAVA_OPTS -jar /app/group-expenses.war"]
