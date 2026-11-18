pipeline {
    agent any

    environment {
        DOCKER_IMAGE = 'bharathdr7/cicd-e2e'
        GITOPS_REPO = 'https://github.com/bharathdr7-gif/cicd-demo-manifests-repo.git'
        GITOPS_BRANCH = 'main'
        SOURCE_BRANCH = 'security/trivy-django-upgrade'
    }

    stages {

        stage('Checkout Source Code') {
            steps {
                echo 'Checking out application source code'

                git branch: "${SOURCE_BRANCH}",
                    credentialsId: 'github-credentials',
                    url: 'https://github.com/bharathdr7-gif/cicd-end-to-end.git'
            }
        }

        stage('Unit Testing') {
            steps {
                echo 'Running Django Unit Tests'

                sh '''
                    docker run --rm \
                        -e DJANGO_SECRET_KEY='ci-test-only-key-not-for-production' \
                        -e DB_ENGINE=sqlite \
                        -e PYTHONDONTWRITEBYTECODE=1 \
                        -v "$WORKSPACE":/app \
                        -w /app \
                        python:3.12-slim \
                        bash -c 'pip install --no-cache-dir --only-binary=:all: --require-hashes -r requirements.txt && python manage.py test'
                '''
            }
        }

        stage('SonarQube Analysis') {
            steps {
                echo 'Running SonarCloud Analysis with Node.js diagnostics'

                withCredentials([
                    string(credentialsId: 'sonarcloud-token', variable: 'SONAR_TOKEN')
                ]) {
                    sh '''
                        set +e

                        LOG_FILE="$WORKSPACE/sonar-node-diagnostics.log"

                        # Start background diagnostic watcher
                        (
                            while true; do
                                echo "===== $(date) =====" >> "$LOG_FILE"

                                echo "--- Node.js processes ---" >> "$LOG_FILE"
                                pgrep -af 'node-runtime/node|bridge-bundle|server.cjs' >> "$LOG_FILE" 2>&1

                                echo "--- Memory usage ---" >> "$LOG_FILE"
                                free -m >> "$LOG_FILE"

                                echo "--- Listening TCP ports ---" >> "$LOG_FILE"
                                ss -ltnp >> "$LOG_FILE" 2>&1

                                sleep 5
                            done
                        ) &

                        WATCHER_PID=$!

                        # Run SonarCloud analysis
                        /opt/sonar-scanner/bin/sonar-scanner -X \
                            -Dsonar.host.url=https://sonarcloud.io \
                            -Dsonar.organization=bharathdr7-gif \
                            -Dsonar.projectKey=bharathdr7-gif_cicd-end-to-end \
                            -Dsonar.exclusions=staticfiles/css/style.css \
                            -Dsonar.branch.name=security/trivy-django-upgrade \
                            -Dsonar.token="$SONAR_TOKEN"

                        SONAR_STATUS=$?

                        # Stop diagnostic watcher
                        kill "$WATCHER_PID" 2>/dev/null
                        wait "$WATCHER_PID" 2>/dev/null

                        echo "===== SonarCloud diagnostic results ====="
                        cat "$LOG_FILE"

                        exit "$SONAR_STATUS"
                    '''
                }
            }
        }

        stage('Build Docker') {
            steps {
                echo 'Building Docker Image'

                sh 'docker build -t ${DOCKER_IMAGE}:${BUILD_NUMBER} .'
            }
        }

        stage('Trivy Security Scan') {
            steps {
                echo 'Scanning Docker Image with Trivy'

                sh '''
                    trivy image \
                        --ignore-unfixed \
                        --severity HIGH,CRITICAL \
                        --exit-code 0 \
                        ${DOCKER_IMAGE}:${BUILD_NUMBER}
                '''
            }
        }

        stage('Push Docker Image') {
            steps {
                echo 'Pushing Docker Image to Docker Hub'

                withCredentials([
                    usernamePassword(
                        credentialsId: 'dockerhub-credentials',
                        usernameVariable: 'DOCKER_USER',
                        passwordVariable: 'DOCKER_PASSWORD'
                    )
                ]) {
                    sh '''
                        echo "$DOCKER_PASSWORD" | docker login \
                            -u "$DOCKER_USER" --password-stdin

                        docker push ${DOCKER_IMAGE}:${BUILD_NUMBER}

                        docker logout
                    '''
                }
            }
        }

        /*
         * TEMPORARILY DISABLED:
         * RDS PostgreSQL migration is pending.
         * Enable these stages only after the migration Job succeeds
         * and the database migration is verified.
         *
         * stage('Checkout GitOps Repository') {
         *     ...
         * }
         *
         * stage('Update Kubernetes Manifest') {
         *     ...
         * }
         */
    }

    post {
        success {
            echo 'Pipeline completed successfully!'
        }

        failure {
            echo 'Pipeline failed. Please check the Jenkins console output.'
        }

        always {
            echo 'Jenkins pipeline execution finished.'
        }
    }
}
