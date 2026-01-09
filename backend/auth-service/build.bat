@echo off 
set "JAVA_HOME=C:\Program Files\Java\jdk-17" 
"C:\Program Files\Java\jdk-17\bin\java" -version 
mvn clean package -DskipTests
