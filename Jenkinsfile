pipeline {
    agent any

    options {
        disableConcurrentBuilds()
        timestamps()
    }

    environment {
        DOCKER_IMAGE = 'bharathdr7/cicd-e2e'

        GITOPS_REPO = 'https://github.com/bharathdr7-gif/cicd-demo-manifests-repo.git'
        GITOPS_BRANCH = 'main'

        SOURCE_BRANCH = 'security/trivy-django-upgrade'

        K8S_NAMESPACE = 'default'
        ARGOCD_NAMESPACE = 'argocd'
        ARGOCD_APP = 'cicd-e2e-app'

        DEPLOYMENT_NAME = 'cicd-e2e'
        MIGRATION_JOB = 'cicd-e2e-migration'

        APP_URL = 'http://192.168.49.2:30730'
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
                    set -e

                    docker run --rm \
                        -e DJANGO_SECRET_KEY='ci-test-only-key-not-for-production' \
                        -e DB_ENGINE=sqlite \
                        -e PYTHONDONTWRITEBYTECODE=1 \
                        -v "$WORKSPACE":/app \
                        -w /app \
                        python:3.12-slim \
                        bash -c '
                            set -e

                            pip install --no-cache-dir \
                                --only-binary=:all: \
                                --require-hashes \
                                -r requirements.txt

                            echo "Checking Django migration consistency"
                            python manage.py makemigrations --check --dry-run

                            echo "Collecting static files"
                            python manage.py collectstatic --noinput

                            echo "Running Django unit tests"
                            python manage.py test
                        '
                '''
            }
        }

        stage('SonarQube Analysis') {
            steps {
                echo 'Running SonarCloud Analysis with Node.js diagnostics'

                withCredentials([
                    string(
                        credentialsId: 'sonarcloud-token',
                        variable: 'SONAR_TOKEN'
                    )
                ]) {
                    sh '''
                        set +e

                        LOG_FILE="$WORKSPACE/sonar-node-diagnostics.log"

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

                        /opt/sonar-scanner/bin/sonar-scanner -X \
                            -Dsonar.host.url=https://sonarcloud.io \
                            -Dsonar.organization=bharathdr7-gif \
                            -Dsonar.projectKey=bharathdr7-gif_cicd-end-to-end \
                            -Dsonar.exclusions=staticfiles/**,**/*.html,**/*.css,**/*.js,**/*.ts,deploy/** \
                            -Dsonar.branch.name=security/trivy-django-upgrade \
                            -Dsonar.token="$SONAR_TOKEN"

                        SONAR_STATUS=$?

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

                sh '''
                    set -e

                    docker build \
                        -t ${DOCKER_IMAGE}:${BUILD_NUMBER} .
                '''
            }
        }

        stage('Trivy Security Scan') {
            steps {
                echo 'Scanning Docker Image with Trivy'

                sh '''
                    set -e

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
                        set -e
                        set +x

                        echo "$DOCKER_PASSWORD" | docker login \
                            -u "$DOCKER_USER" \
                            --password-stdin

                        docker push ${DOCKER_IMAGE}:${BUILD_NUMBER}

                        docker logout
                    '''
                }
            }
        }

        stage('Checkout GitOps Repository') {
            steps {
                echo 'Checking out GitOps repository'

                dir('gitops') {
                    git branch: "${GITOPS_BRANCH}",
                        credentialsId: 'github-credentials',
                        url: "${GITOPS_REPO}"
                }
            }
        }

        stage('Update GitOps Manifests') {
            steps {
                echo 'Updating application and migration image tags'

                dir('gitops') {
                    sh '''
                        set -e

                        NEW_IMAGE="${DOCKER_IMAGE}:${BUILD_NUMBER}"

                        echo "New Docker image: $NEW_IMAGE"

                        sed -i -E \
                          "s|(image: bharathdr7/cicd-e2e:)[^[:space:]]+|\\1${BUILD_NUMBER}|" \
                          deploy.yaml migration-job.yaml

                        echo "Updated Deployment image:"
                        grep 'image:' deploy.yaml

                        echo "Updated Migration Job image:"
                        grep 'image:' migration-job.yaml

                        git diff --check
                        git diff -- deploy.yaml migration-job.yaml
                    '''
                }
            }
        }

        stage('Commit and Push GitOps Changes') {
            steps {
                echo 'Committing and pushing GitOps changes'

                dir('gitops') {
                    withCredentials([
                        usernamePassword(
                            credentialsId: 'github-credentials',
                            usernameVariable: 'GIT_USERNAME',
                            passwordVariable: 'GIT_TOKEN'
                        )
                    ]) {
                        sh '''
                            set -e
                            set +x

                            git config user.name "Jenkins CI"
                            git config user.email "jenkins@users.noreply.github.com"

                            git add deploy.yaml migration-job.yaml

                            git commit -m "Deploy cicd-e2e image ${BUILD_NUMBER}"

                            AUTH=$(printf '%s:%s' \
                                "$GIT_USERNAME" "$GIT_TOKEN" \
                                | base64 | tr -d '\\n')

                            git -c http.extraheader="AUTHORIZATION: basic $AUTH" \
                                push origin "HEAD:${GITOPS_BRANCH}"

                            unset AUTH
                        '''

                        script {
                            env.GITOPS_COMMIT = sh(
                                script: 'git rev-parse HEAD',
                                returnStdout: true
                            ).trim()

                            echo "GitOps commit: ${env.GITOPS_COMMIT}"
                        }
                    }
                }
            }
        }

        stage('Wait for Database Migration') {
            steps {
                echo 'Waiting for Argo CD PreSync migration Job'

                sh '''
                    set -e

                    EXPECTED_IMAGE="${DOCKER_IMAGE}:${BUILD_NUMBER}"

                    echo "Expected migration image: $EXPECTED_IMAGE"

                    echo "Waiting for the new migration Job to appear"

                    for i in $(seq 1 60); do

                        JOB_IMAGE=$(kubectl get job ${MIGRATION_JOB} \
                            -n ${K8S_NAMESPACE} \
                            -o jsonpath='{.spec.template.spec.containers[0].image}' \
                            2>/dev/null || true)

                        if [ "$JOB_IMAGE" = "$EXPECTED_IMAGE" ]; then
                            echo "New migration Job detected: $JOB_IMAGE"
                            break
                        fi

                        echo "Waiting for Argo CD to create the new migration Job..."
                        sleep 10

                    done

                    if [ "$JOB_IMAGE" != "$EXPECTED_IMAGE" ]; then
                        echo "ERROR: New migration Job was not created"
                        kubectl get jobs -n ${K8S_NAMESPACE}
                        exit 1
                    fi

                    echo "Waiting for database migrations to complete"

                    if ! kubectl wait \
                        --for=condition=complete \
                        job/${MIGRATION_JOB} \
                        -n ${K8S_NAMESPACE} \
                        --timeout=300s; then

                        echo "Migration Job failed or timed out"

                        kubectl describe job ${MIGRATION_JOB} \
                            -n ${K8S_NAMESPACE} || true

                        kubectl logs job/${MIGRATION_JOB} \
                            -n ${K8S_NAMESPACE} \
                            --all-containers=true || true

                        exit 1
                    fi

                    echo "Database migration completed successfully"

                    kubectl logs job/${MIGRATION_JOB} \
                        -n ${K8S_NAMESPACE}
                '''
            }
        }

        stage('Wait for Argo CD Sync') {
            steps {
                echo 'Waiting for Argo CD synchronization and health'

                sh '''
                    set -e

                    EXPECTED_REVISION="${GITOPS_COMMIT}"

                    echo "Expected GitOps revision: $EXPECTED_REVISION"

                    for i in $(seq 1 72); do

                        REVISION=$(kubectl get application ${ARGOCD_APP} \
                            -n ${ARGOCD_NAMESPACE} \
                            -o jsonpath='{.status.sync.revision}' \
                            2>/dev/null || true)

                        SYNC_STATUS=$(kubectl get application ${ARGOCD_APP} \
                            -n ${ARGOCD_NAMESPACE} \
                            -o jsonpath='{.status.sync.status}' \
                            2>/dev/null || true)

                        HEALTH_STATUS=$(kubectl get application ${ARGOCD_APP} \
                            -n ${ARGOCD_NAMESPACE} \
                            -o jsonpath='{.status.health.status}' \
                            2>/dev/null || true)

                        echo "Revision: $REVISION"
                        echo "Sync: $SYNC_STATUS"
                        echo "Health: $HEALTH_STATUS"

                        if [ "$REVISION" = "$EXPECTED_REVISION" ] && \
                           [ "$SYNC_STATUS" = "Synced" ] && \
                           [ "$HEALTH_STATUS" = "Healthy" ]; then

                            echo "Argo CD synchronization successful"
                            exit 0
                        fi

                        sleep 10
                    done

                    echo "ERROR: Argo CD did not reach the expected healthy revision"

                    kubectl get application ${ARGOCD_APP} \
                        -n ${ARGOCD_NAMESPACE} -o yaml

                    exit 1
                '''
            }
        }

        stage('Kubernetes Deployment Validation') {
            steps {
                echo 'Validating Kubernetes Deployment'

                sh '''
                    set -e

                    EXPECTED_IMAGE="${DOCKER_IMAGE}:${BUILD_NUMBER}"

                    echo "Checking Deployment image"

                    DEPLOY_IMAGE=$(kubectl get deployment ${DEPLOYMENT_NAME} \
                        -n ${K8S_NAMESPACE} \
                        -o jsonpath='{.spec.template.spec.containers[0].image}')

                    echo "Current image: $DEPLOY_IMAGE"

                    if [ "$DEPLOY_IMAGE" != "$EXPECTED_IMAGE" ]; then
                        echo "ERROR: Deployment image does not match this build"
                        exit 1
                    fi

                    echo "Checking Deployment rollout"

                    kubectl rollout status \
                        deployment/${DEPLOYMENT_NAME} \
                        -n ${K8S_NAMESPACE} \
                        --timeout=300s

                    echo "Checking ready replicas"

                    READY=$(kubectl get deployment ${DEPLOYMENT_NAME} \
                        -n ${K8S_NAMESPACE} \
                        -o jsonpath='{.status.readyReplicas}')

                    DESIRED=$(kubectl get deployment ${DEPLOYMENT_NAME} \
                        -n ${K8S_NAMESPACE} \
                        -o jsonpath='{.spec.replicas}')

                    echo "Ready replicas: $READY"
                    echo "Desired replicas: $DESIRED"

                    if [ "$READY" != "$DESIRED" ] || [ "$READY" != "3" ]; then
                        echo "ERROR: Expected three ready application replicas"
                        exit 1
                    fi

                    echo "Kubernetes Deployment validation successful"
                '''
            }
        }

        stage('Application Smoke Test') {
            steps {
                echo 'Testing application HTTP response'

                sh '''
                    set -e

                    echo "Checking application endpoint: $APP_URL"

                    HTTP_CODE=$(curl -sS \
                        -o /dev/null \
                        -w "%{http_code}" \
                        -H "Host: localhost" \
                        "$APP_URL")

                    echo "Application HTTP status: $HTTP_CODE"

                    if [ "$HTTP_CODE" != "200" ] && \
                       [ "$HTTP_CODE" != "302" ]; then

                        echo "ERROR: Application smoke test failed"
                        exit 1
                    fi

                    echo "Application smoke test successful"
                '''
            }
        }
    }

    post {

        success {
            echo 'Pipeline V2 completed successfully!'
            echo 'Database migration, Argo CD deployment and smoke test passed.'
        }

        failure {
            echo 'Pipeline V2 failed. Check the Jenkins console output.'

            sh '''
                echo "===== Argo CD Application ====="
                kubectl get application cicd-e2e-app \
                    -n argocd || true

                echo "===== Kubernetes Deployment ====="
                kubectl get deployment cicd-e2e \
                    -n default || true

                echo "===== Migration Job ====="
                kubectl get job cicd-e2e-migration \
                    -n default || true

                echo "===== Application Pods ====="
                kubectl get pods -n default \
                    -l app=cicd-e2e || true
            '''
        }

        always {
            echo 'Jenkins pipeline execution finished.'
        }
    }
}
