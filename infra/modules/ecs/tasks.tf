locals {
  image_uri = "${var.repository.url}@${var.image_digest}"

  task_specs = {
    api = {
      command       = tolist(["python", "-m", "canopy.api"])
      database_user = "canopy_reader"
      secret_arns   = tomap({ PGPASSWORD = var.database.runtime_secret_arns.reader })
    }
    writer = {
      command       = tolist(["python", "-m", "canopy.simulator", "--cycles", tostring(var.generator_cycles), "--interval", tostring(var.generator_interval_seconds)])
      database_user = "canopy_writer"
      secret_arns   = tomap({ PGPASSWORD = var.database.runtime_secret_arns.writer })
    }
    bootstrap = {
      command       = tolist(["python", "-m", "canopy.bootstrap", "--initialize"])
      database_user = "postgres"
      secret_arns = tomap({
        PGPASSWORD             = var.database.master_secret_arn
        CANOPY_READER_PASSWORD = var.database.runtime_secret_arns.reader
        CANOPY_WRITER_PASSWORD = var.database.runtime_secret_arns.writer
      })
    }
  }

  tasks = {
    for name, task in local.task_specs : name => task
    if name != "bootstrap" || var.enable_bootstrap_task
  }

  api_container_settings = {
    portMappings = [{ name = "http", containerPort = 8000, hostPort = 8000, protocol = "tcp" }]
    healthCheck = {
      command     = ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health/ready', timeout=3)"]
      interval    = 30
      timeout     = 5
      retries     = 3
      startPeriod = 30
    }
  }

  database_environment = {
    BACKEND       = "postgres"
    PGHOST        = var.database.address
    PGPORT        = tostring(var.database.port)
    PGDATABASE    = var.database.database_name
    PGSSLMODE     = "verify-full"
    PGSSLROOTCERT = "/app/canopy/certs/eu-west-2-bundle.pem"
  }
}

resource "aws_ecs_task_definition" "this" {
  for_each = local.tasks

  family                   = "${var.name}-${each.key}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.execution[each.key].arn
  task_role_arn            = aws_iam_role.task.arn
  skip_destroy             = true

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([merge({
    name                   = each.key
    image                  = local.image_uri
    essential              = true
    command                = each.value.command
    user                   = "10001:10001"
    readonlyRootFilesystem = true
    stopTimeout            = 30
    linuxParameters        = { capabilities = { add = [], drop = ["ALL"] } }
    # Match the empty defaults returned by ECS to avoid revision-only drift.
    mountPoints    = []
    systemControls = []
    volumesFrom    = []
    portMappings   = []
    environment = [
      for name, value in merge(local.database_environment, { PGUSER = each.value.database_user }) : { name = name, value = value }
    ]
    secrets = [
      for name, arn in each.value.secret_arns : { name = name, valueFrom = "${arn}:password::" }
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.this.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = each.key
        "mode"                  = "non-blocking"
        "max-buffer-size"       = "4m"
      }
    }
    }, {
    for name, value in local.api_container_settings : name => value if each.key == "api"
  })])

  tags = merge(var.tags, { Name = "${var.name}-${each.key}" })

  depends_on = [aws_iam_role_policy.execution]
}
