mock_provider "aws" {
  override_during = plan

  mock_resource "aws_ecs_cluster" {
    defaults = { arn = "arn:aws:ecs:eu-west-2:123456789012:cluster/canopyops-ecsv1" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-2:123456789012:log-group:/ecs/canopyops-ecsv1" }
  }
  mock_resource "aws_ecs_task_definition" {
    defaults = { arn = "arn:aws:ecs:eu-west-2:123456789012:task-definition/fictional:1" }
  }
  override_resource {
    target = aws_iam_role.task
    values = { arn = "arn:aws:iam::123456789012:role/fictional-task" }
  }
  override_resource {
    target = aws_iam_role.execution["api"]
    values = { arn = "arn:aws:iam::123456789012:role/fictional-api-execution" }
  }
  override_resource {
    target = aws_iam_role.execution["writer"]
    values = { arn = "arn:aws:iam::123456789012:role/fictional-writer-execution" }
  }
}

variables {
  name           = "canopyops-ecsv1"
  aws_region     = "eu-west-2"
  aws_account_id = "123456789012"
  repository = {
    arn = "arn:aws:ecr:eu-west-2:123456789012:repository/fictional/api"
    url = "123456789012.dkr.ecr.eu-west-2.amazonaws.com/fictional/api"
  }
  image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  database = {
    address           = "canopyops-ecsv1-postgres.fictional.eu-west-2.rds.amazonaws.com"
    port              = 5432
    database_name     = "canopy"
    master_secret_arn = "arn:aws:secretsmanager:eu-west-2:123456789012:secret:fictional/master-abcdef"
    runtime_secret_arns = {
      reader = "arn:aws:secretsmanager:eu-west-2:123456789012:secret:fictional/reader-abcdef"
      writer = "arn:aws:secretsmanager:eu-west-2:123456789012:secret:fictional/writer-abcdef"
    }
  }
  subnet_ids        = { public-a = "subnet-0123456789abcdef0", public-b = "subnet-0123456789abcdef1" }
  security_group_id = "sg-0123456789abcdef0"
  target_group_arn  = "arn:aws:elasticloadbalancing:eu-west-2:123456789012:targetgroup/fictional/0123456789abcdef"
}

run "stopped_hardened_fargate_defaults" {
  command = plan

  assert {
    condition     = aws_ecs_service.api.desired_count == 0 && aws_ecs_service.api.launch_type == "FARGATE" && aws_ecs_service.api.platform_version == "1.4.0" && !aws_ecs_service.api.enable_execute_command && toset(keys(aws_ecs_task_definition.this)) == toset(["api", "writer"])
    error_message = "The module must start no tasks and provision no bootstrap access unless explicitly enabled."
  }

  assert {
    condition = alltrue([
      for name, definition in aws_ecs_task_definition.this : definition.network_mode == "awsvpc" && definition.cpu == "256" && definition.memory == "512" && one(definition.runtime_platform).cpu_architecture == "X86_64" && jsondecode(definition.container_definitions)[0].image == "${var.repository.url}@${var.image_digest}" && jsondecode(definition.container_definitions)[0].readonlyRootFilesystem && jsondecode(definition.container_definitions)[0].user == "10001:10001" && toset(jsondecode(definition.container_definitions)[0].linuxParameters.capabilities.drop) == toset(["ALL"])
    ])
    error_message = "All modes must use the same digest-pinned, non-root, read-only, capability-restricted amd64 image."
  }

  assert {
    condition     = aws_ecs_task_definition.this["api"].execution_role_arn == "arn:aws:iam::123456789012:role/fictional-api-execution" && aws_ecs_task_definition.this["writer"].execution_role_arn == "arn:aws:iam::123456789012:role/fictional-writer-execution" && jsondecode(aws_ecs_task_definition.this["writer"].container_definitions)[0].command == ["python", "-m", "canopy.simulator", "--cycles", "12", "--interval", "5"]
    error_message = "API/writer must use their own execution roles and the writer must have a bounded command."
  }
}

run "iam_secret_log_and_trust_scopes" {
  command = plan

  assert {
    condition     = toset(one([for statement in jsondecode(aws_iam_role_policy.execution["api"].policy).Statement : statement if statement.Sid == "InjectOnlyRequiredSecrets"]).Resource) == toset([var.database.runtime_secret_arns.reader]) && toset(one([for statement in jsondecode(aws_iam_role_policy.execution["writer"].policy).Statement : statement if statement.Sid == "InjectOnlyRequiredSecrets"]).Resource) == toset([var.database.runtime_secret_arns.writer])
    error_message = "API gets the reader secret only, writer gets writer only, and neither gets administrator credentials."
  }

  assert {
    condition = alltrue([
      for name, policy in aws_iam_role_policy.execution : length(jsondecode(policy.policy).Statement) == 4 && policy.role != aws_iam_role.task.name && alltrue([
        for statement in jsondecode(policy.policy).Statement : statement.Resource != "*" || toset(statement.Action) == toset(["ecr:GetAuthorizationToken"])
      ]) && one([for statement in jsondecode(policy.policy).Statement : statement if statement.Sid == "PullExactRepository"]).Resource == [var.repository.arn] && one([for statement in jsondecode(policy.policy).Statement : statement if statement.Sid == "WriteOwnLogStreams"]).Resource == ["arn:aws:logs:eu-west-2:123456789012:log-group:/ecs/canopyops-ecsv1:log-stream:${name}/${name}/*"]
    ])
    error_message = "Only registry authentication may use resource *, repository/log access must be exact and no policies attach to the task role."
  }

  assert {
    condition = alltrue([
      for name, role in aws_iam_role.execution : one(jsondecode(role.assume_role_policy).Statement).Principal.Service == "ecs-tasks.amazonaws.com" && one(jsondecode(role.assume_role_policy).Statement).Condition.StringEquals["aws:SourceAccount"] == var.aws_account_id && one(jsondecode(role.assume_role_policy).Statement).Condition.ArnLike["aws:SourceArn"] == "arn:aws:ecs:eu-west-2:123456789012:*"
      ]) && alltrue([
      for name, definition in aws_ecs_task_definition.this : alltrue([
        for env in jsondecode(definition.container_definitions)[0].environment : !contains(["PGPASSWORD", "CANOPY_READER_PASSWORD", "CANOPY_WRITER_PASSWORD"], env.name)
        ]) && alltrue([
        for secret in jsondecode(definition.container_definitions)[0].secrets : endswith(secret.valueFrom, ":password::")
      ]) && jsondecode(definition.container_definitions)[0].logConfiguration.options["awslogs-group"] == aws_cloudwatch_log_group.this.name && jsondecode(definition.container_definitions)[0].logConfiguration.options["awslogs-stream-prefix"] == name
    ])
    error_message = "Trust must be account/region scoped; secret values stay out of plain environment and log-group/prefix references must match."
  }
}

run "explicit_bootstrap_only" {
  command = plan
  variables {
    enable_bootstrap_task = true
  }
  override_resource {
    target = aws_iam_role.execution["bootstrap"]
    values = { arn = "arn:aws:iam::123456789012:role/fictional-bootstrap-execution" }
  }

  assert {
    condition     = toset(keys(aws_ecs_task_definition.this)) == toset(["api", "writer", "bootstrap"]) && aws_ecs_service.api.desired_count == 0 && toset(one([for statement in jsondecode(aws_iam_role_policy.execution["bootstrap"].policy).Statement : statement if statement.Sid == "InjectOnlyRequiredSecrets"]).Resource) == toset([var.database.master_secret_arn, var.database.runtime_secret_arns.reader, var.database.runtime_secret_arns.writer])
    error_message = "Only the explicitly enabled one-off bootstrap role may inject all three secrets."
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this["bootstrap"].container_definitions)[0].command == ["python", "-m", "canopy.bootstrap", "--initialize"] && toset([for secret in jsondecode(aws_ecs_task_definition.this["bootstrap"].container_definitions)[0].secrets : secret.name]) == toset(["PGPASSWORD", "CANOPY_READER_PASSWORD", "CANOPY_WRITER_PASSWORD"])
    error_message = "Bootstrap must run only the guarded initializer with correctly named secret references."
  }
}

run "approved_activation_and_rollout_settings" {
  command = plan
  variables {
    api_desired_count     = 1
    database_initialized  = true
    runtime_secrets_ready = true
  }

  assert {
    condition     = aws_ecs_service.api.desired_count == 1 && aws_ecs_service.api.deployment_minimum_healthy_percent == 100 && aws_ecs_service.api.deployment_maximum_percent == 200 && one(aws_ecs_service.api.deployment_circuit_breaker).enable && one(aws_ecs_service.api.deployment_circuit_breaker).rollback && one(aws_ecs_service.api.network_configuration).security_groups == toset([var.security_group_id]) && one(aws_ecs_service.api.network_configuration).assign_public_ip && one(aws_ecs_service.api.load_balancer).container_name == "api" && one(aws_ecs_service.api.load_balancer).container_port == 8000 && one(aws_ecs_service.api.load_balancer).target_group_arn == var.target_group_arn
    error_message = "Approved activation must retain rolling deployment protection and the intended network/ALB connection."
  }
}

run "activation_without_attestation_rejected" {
  command = plan
  variables {
    api_desired_count = 1
  }
  expect_failures = [var.api_desired_count]
}

run "activation_with_admin_access_rejected" {
  command = plan
  variables {
    api_desired_count     = 1
    database_initialized  = true
    runtime_secrets_ready = true
    enable_bootstrap_task = true
  }
  expect_failures = [var.api_desired_count]
}

run "mutable_image_tag_rejected" {
  command = plan
  variables {
    image_digest = "latest"
  }
  expect_failures = [var.image_digest]
}

run "continuous_writer_rejected" {
  command = plan
  variables {
    generator_cycles = 0
  }
  expect_failures = [var.generator_cycles]
}

run "foreign_registry_rejected" {
  command = plan
  variables {
    repository = {
      arn = "arn:aws:ecr:eu-west-2:999999999999:repository/fictional/api"
      url = "999999999999.dkr.ecr.eu-west-2.amazonaws.com/fictional/api"
    }
  }
  expect_failures = [var.repository]
}
