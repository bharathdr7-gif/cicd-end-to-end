pipeline {

    agent any

    environment {
        IMAGE_TAG = "${BUILD_NUMBER}"
    }

    stages {

        stage('Checkout') {
            steps {
                git credentialsId: 'github-credentials',
                    url: 'https://github.com/bharathdr7-gif/cicd-end-to-end',
                    branch: 'security/trivy-django-upgrade'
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
                        bash -c 'pip install --no-cache-dir --only-binary=:all: -r requirements.txt && python manage.py test'
                '''
            }
        }

        stage('SonarQube Analysis') {
            steps {
                echo 'Running SonarQube Cloud Analysis'

                withCredentials([
                    string(
                        credentialsId: 'sonarcloud-token',
                        variable: 'SONAR_TOKEN'
                    )
                ]) {
                    sh '''
                        /opt/sonar-scanner/bin/sonar-scanner \
                            -Dsonar.host.url=https://sonarcloud.io \
                            -Dsonar.organization=bharathdr7-gif \
                            -Dsonar.projectKey=bharathdr7-gif_cicd-end-to-end \
                            -Dsonar.branch.name=security/trivy-django-upgrade
                    '''
                }
            }
        }

        stage('Build Docker') {
            steps {
                echo 'Building Docker Image'

                sh '''
                    docker build -t bharathdr7/cicd-e2e:${BUILD_NUMBER} .
                '''
            }
        }

        stage('Trivy Security Scan') {
            steps {
                echo 'Scanning Docker Image for HIGH and CRITICAL vulnerabilities'

                sh '''
                    trivy image \
                        --scanners vuln \
                        --severity HIGH,CRITICAL \
                        --ignore-unfixed \
                        --exit-code 0 \
                        bharathdr7/cicd-e2e:${BUILD_NUMBER}
                '''
            }
        }

        stage('Push the artifacts') {
            steps {
                script {
                    withCredentials([
                        usernamePassword(
                            credentialsId: 'dockerhub-credentials',
                            usernameVariable: 'DOCKER_USERNAME',
                            passwordVariable: 'DOCKER_PASSWORD'
                        )
                    ]) {
                        sh '''
                            echo "$DOCKER_PASSWORD" | docker login \
                                -u "$DOCKER_USERNAME" \
                                --password-stdin

                            docker push bharathdr7/cicd-e2e:${BUILD_NUMBER}

                            docker logout
                        '''
                    }
                }
            }
        }

        stage('Checkout K8S manifest SCM') {
            steps {
                git credentialsId: 'github-credentials',
                    url: 'https://github.com/bharathdr7-gif/cicd-demo-manifests-repo.git',
                    branch: 'main'
            }
        }

        stage('Update K8S manifest & push to Repo') {
            steps {
                script {
                    withCredentials([
                        usernamePassword(
                            credentialsId: 'github-credentials',
                            usernameVariable: 'GIT_USERNAME',
                            passwordVariable: 'GIT_PASSWORD'
                        )
                    ]) {
                        sh '''
                            cat deploy.yaml

                            sed -i "s|bharathdr7/cicd-e2e:[0-9]*|bharathdr7/cicd-e2e:${BUILD_NUMBER}|g" deploy.yaml

                            cat deploy.yaml

                            git config user.name "Jenkins"
                            git config user.email "jenkins@localhost"

                            git add deploy.yaml
                            git commit -m "Updated deploy yaml | Jenkins Pipeline" || true

                            git push https://${GIT_USERNAME}:${GIT_PASSWORD}@github.com/bharathdr7-gif/cicd-demo-manifests-repo.git HEAD:main
                        '''
                    }
                }
            }
        }
    }
}
