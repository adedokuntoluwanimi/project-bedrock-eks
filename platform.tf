module "load_balancer_controller_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.58"

  role_name                              = "project-bedrock-load-balancer-controller"
  attach_load_balancer_controller_policy = true

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:aws-load-balancer-controller"]
    }
  }

  tags = local.common_tags
}

module "carts_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-assumable-role-with-oidc"
  version = "~> 5.58"

  create_role                   = true
  role_name                     = "project-bedrock-carts"
  provider_url                  = module.eks.oidc_provider
  oidc_fully_qualified_subjects = ["system:serviceaccount:retail-app:carts"]
  role_policy_arns              = [aws_iam_policy.carts.arn]

  tags = local.common_tags
}

resource "aws_iam_policy" "carts" {
  name        = "project-bedrock-carts-dynamodb"
  description = "Allows the carts service to use only its DynamoDB table."
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "dynamodb:BatchGetItem",
        "dynamodb:BatchWriteItem",
        "dynamodb:DeleteItem",
        "dynamodb:DescribeTable",
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:Query",
        "dynamodb:Scan",
        "dynamodb:UpdateItem"
      ]
      Resource = [
        aws_dynamodb_table.carts.arn,
        "${aws_dynamodb_table.carts.arn}/index/*"
      ]
    }]
  })
  tags = local.common_tags
}

resource "helm_release" "load_balancer_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "1.14.0"
  namespace  = "kube-system"

  values = [yamlencode({
    clusterName = module.eks.cluster_name
    region      = var.aws_region
    vpcId       = module.vpc.vpc_id
    serviceAccount = {
      create = true
      name   = "aws-load-balancer-controller"
      annotations = {
        "eks.amazonaws.com/role-arn" = module.load_balancer_controller_role.iam_role_arn
      }
    }
  })]

  depends_on = [module.eks]
}

resource "kubernetes_namespace_v1" "retail" {
  metadata {
    name = "retail-app"
    labels = {
      Project = "tinyuka-2025-capstone"
    }
  }

  depends_on = [module.eks]
}

resource "kubernetes_secret_v1" "catalog_database" {
  metadata {
    name      = "catalog-db"
    namespace = kubernetes_namespace_v1.retail.metadata[0].name
  }

  data = {
    RETAIL_CATALOG_PERSISTENCE_USER     = jsondecode(aws_secretsmanager_secret_version.database.secret_string).mysql.username
    RETAIL_CATALOG_PERSISTENCE_PASSWORD = jsondecode(aws_secretsmanager_secret_version.database.secret_string).mysql.password
  }
}

resource "kubernetes_secret_v1" "orders_database" {
  metadata {
    name      = "orders-db"
    namespace = kubernetes_namespace_v1.retail.metadata[0].name
  }

  data = {
    RETAIL_ORDERS_PERSISTENCE_USERNAME = jsondecode(aws_secretsmanager_secret_version.database.secret_string).postgres.username
    RETAIL_ORDERS_PERSISTENCE_PASSWORD = jsondecode(aws_secretsmanager_secret_version.database.secret_string).postgres.password
  }
}

resource "helm_release" "retail_store" {
  name                       = "retail-store"
  chart                      = "${path.module}/deploy/retail-store"
  namespace                  = kubernetes_namespace_v1.retail.metadata[0].name
  disable_openapi_validation = true

  values = [yamlencode({
    cart = {
      serviceAccount = {
        name = "carts"
        annotations = {
          "eks.amazonaws.com/role-arn" = module.carts_role.iam_role_arn
        }
      }
      app = {
        persistence = {
          provider = "dynamodb"
          dynamodb = {
            tableName   = aws_dynamodb_table.carts.name
            createTable = false
          }
        }
      }
      dynamodb = { create = false }
    }
    catalog = {
      resources = {
        requests = {
          cpu    = "100m"
          memory = "128Mi"
        }
        limits = {
          memory = "256Mi"
        }
      }
      app = {
        persistence = {
          provider = "mysql"
          endpoint = "${aws_db_instance.catalog.address}:${aws_db_instance.catalog.port}"
          database = aws_db_instance.catalog.db_name
          secret = {
            create = false
            name   = kubernetes_secret_v1.catalog_database.metadata[0].name
          }
        }
      }
      mysql = { create = false }
    }
    checkout = {
      resources = {
        requests = {
          cpu    = "100m"
          memory = "128Mi"
        }
        limits = {
          memory = "256Mi"
        }
      }
      app = {
        persistence = {
          provider = "redis"
          redis = {
            endpoint = "checkout-redis:6379"
            tls      = false
          }
        }
        endpoints = { orders = "http://orders:80" }
      }
      redis = { create = true }
    }
    orders = {
      app = {
        persistence = {
          provider = "postgres"
          endpoint = "${aws_db_instance.orders.address}:${aws_db_instance.orders.port}"
          database = aws_db_instance.orders.db_name
          secret = {
            create = false
            name   = kubernetes_secret_v1.orders_database.metadata[0].name
          }
        }
        messaging = {
          provider = "rabbitmq"
          rabbitmq = {
            addresses = ["rabbitmq:5672"]
            secret = {
              create   = true
              name     = "orders-rabbitmq"
              username = "orders"
              password = random_password.rabbitmq.result
            }
          }
        }
      }
      postgresql = { create = false }
      rabbitmq   = { create = false }
    }
    ui = {
      app = {
        endpoints = {
          catalog  = "http://catalog:80"
          carts    = "http://carts:80"
          checkout = "http://checkout:80"
          orders   = "http://orders:80"
        }
      }
      ingress = {
        enabled   = true
        className = "alb"
        annotations = {
          "alb.ingress.kubernetes.io/scheme"           = "internet-facing"
          "alb.ingress.kubernetes.io/target-type"      = "ip"
          "alb.ingress.kubernetes.io/healthcheck-path" = "/actuator/health/liveness"
        }
        hosts = []
      }
    }
    rabbitmq = {
      username = "orders"
      password = random_password.rabbitmq.result
    }
  })]

  depends_on = [
    helm_release.load_balancer_controller,
    aws_db_instance.catalog,
    aws_db_instance.orders,
    aws_dynamodb_table.carts,
    kubernetes_secret_v1.catalog_database,
    kubernetes_secret_v1.orders_database
  ]
}
